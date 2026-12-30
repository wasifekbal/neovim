local M = {}

local config_dir = vim.fs.normalize(vim.fn.stdpath("config"))
local timer = nil
local pending = {}
local watchers = {}
local tracked_keymaps = {}

local script_order = {
  "lua/config/globals.lua",
  "lua/config/options.lua",
  "lua/config/keymaps.lua",
  "lua/config/autocmds.lua",
}

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "Config reload" })
end

local function module_name(path)
  local prefix = config_dir .. "/lua/"
  if not vim.startswith(path, prefix) or not path:match("%.lua$") then
    return nil
  end
  return path:sub(#prefix + 1):gsub("%.lua$", ""):gsub("/", ".")
end

local function execute_file(path)
  local chunk, err = loadfile(path)
  if not chunk then
    return false, err
  end
  local ok, result = pcall(chunk)
  if not ok then
    return false, result
  end
  return true, result
end

local function record_mapping(recorded, mode, lhs)
  if type(mode) == "table" then
    for _, item in ipairs(mode) do
      record_mapping(recorded, item, lhs)
    end
    return
  end
  recorded[mode] = recorded[mode] or {}
  recorded[mode][lhs] = true
end

local function load_keymaps()
  local path = config_dir .. "/lua/config/keymaps.lua"
  local recorded = {}
  local set_keymap = vim.api.nvim_set_keymap
  local keymap_set = vim.keymap.set

  vim.api.nvim_set_keymap = function(mode, lhs, rhs, opts)
    record_mapping(recorded, mode, lhs)
    return set_keymap(mode, lhs, rhs, opts)
  end
  vim.keymap.set = function(mode, lhs, rhs, opts)
    record_mapping(recorded, mode, lhs)
    return keymap_set(mode, lhs, rhs, opts)
  end

  package.loaded["config.keymaps"] = nil
  local ok, err = execute_file(path)

  vim.api.nvim_set_keymap = set_keymap
  vim.keymap.set = keymap_set

  if not ok then
    return false, err
  end

  for mode, keys in pairs(tracked_keymaps) do
    for lhs in pairs(keys) do
      if not (recorded[mode] and recorded[mode][lhs]) then
        pcall(vim.api.nvim_del_keymap, mode, lhs)
      end
    end
  end

  tracked_keymaps = recorded
  return true
end

function M.load_keymaps()
  local ok, err = load_keymaps()
  if not ok then
    error(("Failed to load keymaps: %s"):format(err))
  end
end

local function collect_plugin_names(spec, names)
  if type(spec) == "string" then
    names[#names + 1] = spec:match("([^/]+)$")
  elseif type(spec) ~= "table" then
    return
  elseif #spec > 1 then
    for _, entry in ipairs(spec) do
      collect_plugin_names(entry, names)
    end
  elseif type(spec[1]) == "string" then
    names[#names + 1] = spec.name or spec[1]:match("([^/]+)$")
  elseif spec.name then
    names[#names + 1] = spec.name
  elseif type(spec[1]) == "table" then
    collect_plugin_names(spec[1], names)
  end
end

local function reload_plugin_files(paths)
  local names = {}
  for _, path in ipairs(paths) do
    local ok, spec = execute_file(path)
    if not ok then
      notify(("Failed to load %s: %s"):format(path, spec), vim.log.levels.ERROR)
      return false
    end
    if type(spec) ~= "table" then
      notify(("Invalid plugin spec in %s"):format(path), vim.log.levels.ERROR)
      return false
    end
    collect_plugin_names(spec, names)
  end

  local Plugin = require("lazy.core.plugin")
  local ok, err = pcall(Plugin.load)
  if not ok then
    notify(("Failed to reload plugin specs: %s"):format(err), vim.log.levels.ERROR)
    return false
  end

  local Config = require("lazy.core.config")
  local Loader = require("lazy.core.loader")
  local reloaded = {}
  for _, name in ipairs(names) do
    local plugin = Config.plugins[name]
    if plugin and plugin._ and plugin._.loaded and not reloaded[name] then
      reloaded[name] = true
      local load_ok, load_err = pcall(Loader.reload, plugin)
      if not load_ok then
        notify(("Failed to reload %s: %s"):format(name, load_err), vim.log.levels.ERROR)
        ok = false
      end
    end
  end

  vim.api.nvim_exec_autocmds("User", { pattern = "LazyRender", modeline = false })
  vim.api.nvim_exec_autocmds("User", { pattern = "LazyReload", modeline = false })
  return ok
end

function M.reload(paths)
  if type(paths) == "string" then
    paths = { paths }
  end

  local changed = {}
  for _, path in ipairs(paths) do
    path = vim.fs.normalize(vim.fn.fnamemodify(path, ":p"))
    if vim.startswith(path, config_dir .. "/") and path:match("%.lua$") then
      changed[path] = true
    end
  end

  local ok = true
  local applied = 0

  for _, rel in ipairs(script_order) do
    local path = config_dir .. "/" .. rel
    if changed[path] then
      changed[path] = nil
      local ran, err
      if rel == "lua/config/keymaps.lua" then
        ran, err = load_keymaps()
      else
        package.loaded[module_name(path)] = nil
        ran, err = execute_file(path)
      end
      if not ran then
        ok = false
        notify(("Failed to reload %s: %s"):format(rel, err), vim.log.levels.ERROR)
      else
        applied = applied + 1
      end
    end
  end

  local plugin_files = {}
  local restart_files = {}
  for path in pairs(changed) do
    local rel = path:sub(#config_dir + 2)
    if rel == "init.lua" or rel == "lua/config/init.lua" or rel == "lua/config/hot_reload.lua" then
      restart_files[#restart_files + 1] = rel
    elseif vim.startswith(rel, "lua/plugins/") then
      plugin_files[#plugin_files + 1] = path
    else
      local modname = module_name(path)
      if modname then
        package.loaded[modname] = nil
        local loaded, err = pcall(require, modname)
        if not loaded then
          ok = false
          notify(("Failed to reload %s: %s"):format(rel, err), vim.log.levels.ERROR)
        else
          applied = applied + 1
        end
      end
    end
  end

  if #plugin_files > 0 then
    table.sort(plugin_files)
    ok = reload_plugin_files(plugin_files) and ok
    applied = applied + #plugin_files
  end

  if #restart_files > 0 then
    table.sort(restart_files)
    notify(("Restart Nvim to apply changes to %s"):format(table.concat(restart_files, ", ")), vim.log.levels.WARN)
  elseif ok and applied > 0 then
    notify("Config reloaded")
  end

  return ok
end

local function queue(path)
  path = vim.fs.normalize(vim.fn.fnamemodify(path, ":p"))
  if not vim.startswith(path, config_dir .. "/") or not path:match("%.lua$") then
    return
  end

  pending[path] = true
  timer:stop()
  timer:start(150, 0, function()
    local paths = {}
    for pending_path in pairs(pending) do
      paths[#paths + 1] = pending_path
    end
    pending = {}
    vim.schedule(function()
      M.reload(paths)
    end)
  end)
end

local function stop_watchers()
  for _, handle in ipairs(watchers) do
    handle:stop()
    handle:close()
  end
  watchers = {}
end

local function watch_dir(dir)
  local handle = vim.uv.new_fs_event()
  if not handle then
    return
  end
  local ok, err = handle:start(dir, {}, function(err, filename)
    if err or not filename or not filename:match("%.lua$") then
      return
    end
    local path = vim.fs.joinpath(dir, filename)
    vim.schedule(function()
      queue(path)
    end)
  end)
  if ok then
    watchers[#watchers + 1] = handle
  else
    handle:close()
  end
end

local function watch_tree(dir)
  watch_dir(dir)
  local req = vim.uv.fs_scandir(dir)
  if not req then
    return
  end
  while true do
    local name, kind = vim.uv.fs_scandir_next(req)
    if not name then
      break
    end
    if kind == "directory" and not name:match("^%.") then
      watch_tree(vim.fs.joinpath(dir, name))
    end
  end
end

function M.start_watchers()
  stop_watchers()
  watch_dir(config_dir)
  watch_tree(config_dir .. "/lua")
end

function M.setup()
  timer = assert(vim.uv.new_timer())

  local group = vim.api.nvim_create_augroup("ConfigHotReload", { clear = true })
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    pattern = "*.lua",
    callback = function(args)
      queue(vim.api.nvim_buf_get_name(args.buf))
    end,
  })

  if #vim.api.nvim_list_uis() > 0 then
    M.start_watchers()
  else
    vim.api.nvim_create_autocmd("UIEnter", {
      group = group,
      once = true,
      callback = M.start_watchers,
    })
  end
end

return M
