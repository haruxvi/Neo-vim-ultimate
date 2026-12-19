---@class neon.containers
--- Contenedores sin salir de Neovim: un picker de Docker con sus logs al lado (shell, logs en vivo,
--- iniciar/detener, reiniciar, abrir su puerto en el navegador, borrar) y docker compose del proyecto.
--- Kubernetes va con k9s flotante (;K, en plugins/tools.lua).
local M = {}

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "Neon · contenedores" })
end

local function term(cmd, title, auto_close)
  Snacks.terminal(cmd, {
    cwd = LazyVim.root(),
    auto_close = auto_close or false, -- logs y compose: la salida queda a la vista
    win = { position = "float", border = "rounded", title = " " .. title .. " " },
  })
end

--- docker <args> en segundo plano, avisando cómo terminó
local function docker(args, done)
  vim.system(
    vim.list_extend({ "docker" }, args),
    { text = true },
    vim.schedule_wrap(function(r)
      if r.code == 0 then
        notify(done)
      else
        notify(vim.trim((r.stderr or "") ~= "" and r.stderr or r.stdout or ""), vim.log.levels.ERROR)
      end
    end)
  )
end

---@return table[]? items, string? err
function M.list()
  local r = vim.system({ "docker", "ps", "-a", "--format", "{{json .}}" }, { text = true }):wait(15000)
  if r.code ~= 0 then
    return nil, vim.trim(r.stderr or "")
  end
  local items = {}
  for line in (r.stdout or ""):gmatch("[^\r\n]+") do
    local ok, c = pcall(vim.json.decode, line)
    if ok and type(c) == "table" and c.ID then
      items[#items + 1] = {
        text = table.concat({ c.Names or "", c.Image or "", c.Status or "" }, " "),
        id = c.ID,
        name = c.Names or c.ID,
        image = c.Image or "",
        status = c.Status or "",
        ports = c.Ports or "",
        running = c.State == "running",
      }
    end
  end
  return items
end

function M.shell(item)
  if not item.running then
    return notify(item.name .. " está detenido: <c-s> en el picker lo inicia", vim.log.levels.WARN)
  end
  local cmd =
    { "docker", "exec", "-it", item.id, "sh", "-c", "command -v bash >/dev/null 2>&1 && exec bash || exec sh" }
  term(cmd, item.name .. " · shell", true)
end

--- El primer puerto publicado ("0.0.0.0:8080->80/tcp" → 8080)
function M.port(item)
  return item.ports:match(":(%d+)%->")
end

function M.containers()
  if vim.fn.executable("docker") == 0 then
    return notify("Docker no está instalado: neon doctor docker te dice cómo", vim.log.levels.WARN)
  end
  local items, err = M.list()
  if not items then
    return notify(
      "Docker no responde: " .. err .. "\n¿Está corriendo el motor? (neon doctor docker)",
      vim.log.levels.ERROR
    )
  end
  if #items == 0 then
    return notify("No hay contenedores. Con un compose en el proyecto: <leader>ku")
  end
  Snacks.picker.pick({
    title = "Contenedores · ⏎ shell · ^l logs · ^s iniciar/detener · ^e reiniciar · ^o abrir puerto · ^x borrar",
    items = items,
    format = function(item)
      return {
        { item.running and "● " or "○ ", item.running and "DiagnosticOk" or "Comment" },
        { item.name, "SnacksPickerFile" },
        { "  " .. item.image, "Comment" },
        { "  " .. item.status },
      }
    end,
    preview = function(ctx)
      local r = vim.system({ "docker", "logs", "--tail", "200", ctx.item.id }, { text = true }):wait(5000)
      ctx.preview:reset()
      ctx.preview:set_lines(vim.split(vim.trim((r.stdout or "") .. (r.stderr or "")), "\n"))
      ctx.preview:set_title(ctx.item.name .. " · logs")
    end,
    confirm = function(picker, item)
      picker:close()
      if item then
        M.shell(item)
      end
    end,
    actions = {
      logs = function(picker, item)
        picker:close()
        term({ "docker", "logs", "-f", "--tail", "500", item.id }, item.name .. " · logs")
      end,
      toggle = function(picker, item)
        picker:close()
        docker(
          { item.running and "stop" or "start", item.id },
          item.name .. (item.running and " detenido" or " iniciado")
        )
      end,
      restart = function(picker, item)
        picker:close()
        docker({ "restart", item.id }, item.name .. " reiniciado")
      end,
      open_port = function(picker, item)
        local port = M.port(item)
        if not port then
          return notify(item.name .. " no publica puertos", vim.log.levels.WARN)
        end
        picker:close()
        require("neon.web").open("http://localhost:" .. port)
      end,
      remove = function(picker, item)
        if vim.fn.confirm(("¿Borrar el contenedor %s?"):format(item.name), "&Sí\n&No", 2) == 1 then
          picker:close()
          docker({ "rm", "-f", item.id }, item.name .. " borrado")
        end
      end,
    },
    win = {
      input = {
        keys = {
          ["<c-l>"] = { "logs", mode = { "n", "i" } },
          ["<c-s>"] = { "toggle", mode = { "n", "i" } },
          ["<c-e>"] = { "restart", mode = { "n", "i" } },
          ["<c-o>"] = { "open_port", mode = { "n", "i" } },
          ["<c-x>"] = { "remove", mode = { "n", "i" } },
        },
      },
    },
  })
end

M.compose_files = { "compose.yaml", "compose.yml", "docker-compose.yaml", "docker-compose.yml" }
local compose_args = {
  up = { "up", "-d" },
  down = { "down" },
  logs = { "logs", "-f", "--tail", "200" },
  ps = { "ps" },
  restart = { "restart" },
  build = { "build" },
}
M.compose_actions = vim.tbl_keys(compose_args)

--- docker compose del proyecto (busca compose.yaml / docker-compose.yml hacia arriba)
---@param action string
function M.compose(action)
  local args = compose_args[action]
  if not args then
    return notify("Acción de compose desconocida: " .. tostring(action), vim.log.levels.ERROR)
  end
  local file = vim.fs.find(M.compose_files, { upward = true, path = LazyVim.root() })[1]
  if not file then
    return notify("No hay compose.yaml ni docker-compose.yml en el proyecto", vim.log.levels.WARN)
  end
  term(vim.list_extend({ "docker", "compose", "-f", file }, args), "compose " .. action)
end

function M.setup()
  vim.api.nvim_create_user_command("Compose", function(o)
    M.compose(o.args ~= "" and o.args or "up")
  end, {
    nargs = "?",
    complete = function()
      return M.compose_actions
    end,
    desc = "docker compose del proyecto (up, down, logs, ps, restart, build)",
  })
end

return M
