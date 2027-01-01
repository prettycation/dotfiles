local source, dest = vim.env.TEST_SOURCE, vim.env.TEST_DEST
local calls = 0
-- Stand in for chezmoi.nvim, keeping the real CLI and the hook's arguments.
package.loaded["chezmoi.commands"] = {
  apply = function(opts)
    calls = calls + 1
    local cmd = { "chezmoi", "apply", "--no-tty", "--refresh-externals=never" }
    vim.list_extend(cmd, opts.args)
    vim.list_extend(cmd, opts.targets)
    local result = vim.system(cmd):wait(5000)
    opts.on_exit(nil, result.code)
  end,
}
dofile(vim.env.TEST_ROOT .. "/hook.lua")

local function save(name, text, expected)
  local path = source .. "/" .. name
  assert(vim.fn.writefile({ text }, path) == 0)
  vim.api.nvim_exec_autocmds("BufWritePost", { pattern = path })
  local status = vim.api.nvim_exec2("ChezmoiSaveStatus", { output = true }).output
  assert(status == (expected or "No outstanding chezmoi saves"), name .. " got " .. status)
end

save("dot_plain", "plain")
assert(vim.fn.readfile(dest .. "/.plain")[1] == "plain")
save("dot_demo.tmpl", '{{ lower "PUBLIC" }}')
assert(vim.fn.readfile(dest .. "/.demo")[1] == "public")
save("dot_demo.tmpl", '{{ bitwarden "item" "example" }}', "pending dot_demo.tmpl")
assert(vim.fn.readfile(dest .. "/.demo")[1] == "public")
save("dot_demo.tmpl", "public")
vim.fn.writefile({}, source .. "/.chezmoiignore")
save("dot_ignored.tmpl", "{{ fail \"broken\" }}", "failed dot_ignored.tmpl")
vim.fn.writefile({ ".ignored" }, source .. "/.chezmoiignore")
save("dot_ignored.tmpl", "ignored")
assert(vim.fn.filereadable(dest .. "/.ignored") == 0)
assert(calls == 3)
vim.fn.mkdir(source .. "/dot_ssh", "p")
save("dot_ssh/private_config", "private", "pending dot_ssh/private_config")
