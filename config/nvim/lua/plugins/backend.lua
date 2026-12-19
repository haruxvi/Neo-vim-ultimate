-- Backend: Java/Spring Boot sobre el extra lang.java (nvim-jdtls + Lombok + debug + tests),
-- APIs REST/GraphQL con Hurl (archivos .hurl, con asserts), SQL (vim-dadbod vía extra lang.sql).
local neon = require("neon")

if not (neon.has_profile("backend") or neon.has_profile("mobile")) then
  return {}
end

--- JDKs instalados por versión mayor (Scoop, mise, macOS, Linux, JAVA_HOME)
---@return table<integer, string> home por versión
local function find_jdks()
  local home, found = vim.uv.os_homedir() or "", {}
  local java_bin = neon.is_win and "java.exe" or "java"
  local function add(version, path)
    if
      path
      and path ~= ""
      and not found[version]
      and vim.fn.executable(vim.fs.joinpath(path, "bin", java_bin)) == 1
    then
      found[version] = path
    end
  end
  local function last(pattern)
    local list = vim.fn.glob(pattern, true, true) -- nosuf: ignora 'wildignore'
    return list[#list]
  end
  for _, v in ipairs({ 25, 21, 17 }) do
    add(v, vim.fs.joinpath(home, "scoop", "apps", ("temurin%d-jdk"):format(v), "current"))
    add(v, last(vim.fs.joinpath(home, ".local", "share", "mise", "installs", "java", ("temurin-%d*"):format(v))))
    add(v, last(("/Library/Java/JavaVirtualMachines/*%d*.jdk/Contents/Home"):format(v)))
    add(v, last(("/usr/lib/jvm/*-%d-*"):format(v)))
  end
  local env_home = vim.env.JAVA_HOME
  if env_home and env_home ~= "" then
    local release = vim.fs.joinpath(env_home, "release")
    local f = io.open(release, "r")
    local version = f and tonumber((f:read("*a") or ""):match('JAVA_VERSION="(%d+)')) or nil
    if f then
      f:close()
    end
    if version then
      add(version, env_home)
    end
  end
  return found
end

return {
  -- Spring Boot Language Server: completado de application.yml/properties, beans,
  -- @Value, navegación de endpoints (:SpringBoot*). Se cuelga de jdtls.
  {
    "JavaHello/spring-boot.nvim",
    ft = { "java", "yaml", "jproperties" },
    dependencies = { "mfussenegger/nvim-jdtls" },
    opts = function()
      -- Mason expone share/vscode-spring-boot-tools/language-server.jar suelto (sin su lib/)
      -- y no siempre enlaza los jars de extensión: se usan las rutas reales del paquete.
      -- Si no existen, el plugin hace su propia búsqueda.
      local pkg = vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "packages", "vscode-spring-boot-tools", "extension")
      local glob = function(pattern)
        return vim.fn.glob(vim.fs.joinpath(pkg, pattern), true, true) -- nosuf: ignora 'wildignore'
      end
      local ls = glob("language-server/spring-boot-language-server-*-exec.jar")
      local jars = glob("jars/*.jar")
      return {
        ls_path = ls[1],
        jars = #jars > 0 and jars or nil,
        -- Superficie mínima: sin el servidor MCP embebido, que abre un puerto TCP
        server = { settings = { ["boot-java"] = { ai = { ["mcp-server-enabled"] = false } } } },
      }
    end,
  },
  {
    "mason-org/mason.nvim",
    opts = { ensure_installed = { "vscode-spring-boot-tools" } },
  },
  {
    "mfussenegger/nvim-jdtls",
    opts = function(_, opts)
      -- jdtls (1.6x) necesita Java 25 para ejecutarse; los proyectos compilan con su JDK
      -- (runtimes 17/21/25). Se arranca jdtls con el Java más nuevo disponible.
      local jdks = find_jdks()
      local runtime_java = jdks[25]
      if runtime_java and type(opts.cmd) == "table" and not vim.tbl_contains(opts.cmd, "--java-executable") then
        vim.list_extend(
          opts.cmd,
          { "--java-executable", vim.fs.joinpath(runtime_java, "bin", neon.is_win and "java.exe" or "java") }
        )
      elseif not runtime_java then
        vim.schedule(function()
          vim.notify("jdtls necesita Java 25 para ejecutarse (instala Temurin 25: neon install)", vim.log.levels.WARN)
        end)
      end
      local runtimes = {}
      for _, v in ipairs({ 17, 21, 25 }) do
        if jdks[v] then
          runtimes[#runtimes + 1] = { name = "JavaSE-" .. v, path = jdks[v], default = v == 25 or nil }
        end
      end

      local previous = opts.jdtls
      opts.jdtls = function(config)
        if type(previous) == "function" then
          config = previous(config) or config
        elseif type(previous) == "table" then
          config = vim.tbl_deep_extend("force", config, previous)
        end
        config.init_options = config.init_options or {}
        local bundles = config.init_options.bundles or {}
        local have = {}
        for _, b in ipairs(bundles) do
          have[vim.fs.basename(b)] = true
        end
        local function add(list)
          for _, jar in ipairs(list or {}) do
            if not have[vim.fs.basename(jar)] then
              have[vim.fs.basename(jar)] = true
              bundles[#bundles + 1] = jar
            end
          end
        end
        -- Debug y tests de Java: Mason expone los jars sin versión en share/ y LazyVim busca
        -- "plugin-*jar", así que no los encuentra. Se toman del paquete (debug + tests).
        local pkgs = vim.fs.joinpath(vim.fn.stdpath("data"), "mason", "packages")
        local glob = function(...)
          return vim.fn.glob(vim.fs.joinpath(pkgs, ...), true, true) -- nosuf: ignora 'wildignore'
        end
        add(glob("java-debug-adapter", "extension", "server", "com.microsoft.java.debug.plugin-*.jar"))
        add(vim.tbl_filter(function(jar)
          local name = vim.fs.basename(jar)
          return not name:find("runner%-jar%-with%-dependencies") and not name:find("jacocoagent")
        end, glob("java-test", "extension", "server", "*.jar")))
        -- Spring Boot: extensiones de jdtls (beans, @Value, endpoints...)
        local ok, spring = pcall(require, "spring_boot")
        if ok and type(spring.java_extensions) == "function" then
          add(spring.java_extensions())
        end
        config.init_options.bundles = bundles
        return config
      end
      opts.settings = vim.tbl_deep_extend("force", opts.settings or {}, {
        java = {
          configuration = { updateBuildConfiguration = "automatic", runtimes = runtimes },
          eclipse = { downloadSources = true },
          maven = { downloadSources = true },
          references = { includeDecompiledSources = true },
          implementationsCodeLens = { enabled = true },
          referencesCodeLens = { enabled = true },
          signatureHelp = { enabled = true },
          format = { enabled = true },
          completion = {
            favoriteStaticMembers = {
              "org.junit.jupiter.api.Assertions.*",
              "org.assertj.core.api.Assertions.*",
              "org.mockito.Mockito.*",
              "org.mockito.ArgumentMatchers.*",
              "org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*",
              "org.springframework.test.web.servlet.result.MockMvcResultMatchers.*",
            },
            importOrder = { "java", "javax", "jakarta", "org", "com", "" },
          },
          sources = { organizeImports = { starThreshold = 9999, staticStarThreshold = 9999 } },
        },
      })
      -- OPSEC: importar con Gradle/Maven ejecuta el build del proyecto y baja dependencias
      if neon.opsec then
        opts.settings.java = vim.tbl_deep_extend("force", opts.settings.java, {
          import = { gradle = { enabled = false }, maven = { enabled = false } },
          configuration = { updateBuildConfiguration = "disabled" },
          eclipse = { downloadSources = false },
          maven = { downloadSources = false },
        })
      end
    end,
  },

  -- Cliente REST/GraphQL: Hurl (CLI open source, sirve también en CI) dentro de Neovim
  {
    "jellydn/hurl.nvim",
    cond = vim.fn.executable("hurl") == 1,
    ft = "hurl",
    dependencies = { "MunifTanjim/nui.nvim", "nvim-lua/plenary.nvim" },
    opts = { mode = "split", split_position = "right", split_size = "45%", show_notification = false },
    keys = {
      { "<leader>R", "", desc = "+rest (hurl)", ft = "hurl" },
      { "<leader>Rs", "<cmd>HurlRunnerAt<cr>", desc = "Enviar request bajo el cursor", ft = "hurl" },
      { "<leader>Rs", ":HurlRunner<cr>", mode = "x", desc = "Enviar selección", ft = "hurl" },
      { "<leader>RA", "<cmd>HurlRunner<cr>", desc = "Enviar todo el archivo", ft = "hurl" },
      { "<leader>Re", "<cmd>HurlRunnerToEntry<cr>", desc = "Ejecutar hasta esta entrada", ft = "hurl" },
      { "<leader>Rv", "<cmd>HurlVerbose<cr>", desc = "Modo verbose", ft = "hurl" },
      { "<leader>Rm", "<cmd>HurlToggleMode<cr>", desc = "Split / popup", ft = "hurl" },
    },
  },
  {
    "nvim-treesitter/nvim-treesitter",
    opts = { ensure_installed = { "hurl" } },
  },

  -- Rust: el config del extra de LazyVim corre `uname` (no existe en Windows) y arma la ruta
  -- de liblldb como .dylib fuera de Linux, así que codelldb no depura en Windows. Mismo
  -- config, con la librería correcta en cada sistema.
  {
    "mrcjkb/rustaceanvim",
    optional = true,
    config = function(_, opts)
      if LazyVim.has("mason.nvim") then
        local lib = neon.is_win and "$MASON/opt/lldb/bin/liblldb.dll"
          or ("$MASON/opt/lldb/lib/liblldb" .. (neon.is_mac and ".dylib" or ".so"))
        opts.dap = {
          adapter = require("rustaceanvim.config").get_codelldb_adapter(vim.fn.exepath("codelldb"), vim.fn.expand(lib)),
        }
      end
      -- OPSEC: build.rs y las macros procedurales son código del proyecto; cargo, sin red
      if neon.opsec then
        opts = vim.tbl_deep_extend("force", opts or {}, {
          server = {
            default_settings = {
              ["rust-analyzer"] = {
                cargo = { buildScripts = { enable = false }, extraEnv = { CARGO_NET_OFFLINE = "true" } },
                procMacro = { enable = false },
                checkOnSave = false,
              },
            },
          },
        })
      end
      vim.g.rustaceanvim = vim.tbl_deep_extend("keep", vim.g.rustaceanvim or {}, opts or {})
      if vim.fn.executable("rust-analyzer") == 0 then
        LazyVim.error(
          "**rust-analyzer** no está en el PATH: instálalo con `rustup component add rust-analyzer`",
          { title = "rustaceanvim" }
        )
      end
    end,
  },

  -- SQL: dadbod-ui (extra lang.sql). <leader>D abre la UI de bases de datos.
  {
    "kristijanhusak/vim-dadbod-ui",
    optional = true,
    init = function()
      vim.g.db_ui_use_nerd_fonts = 1
      vim.g.db_ui_show_database_icon = 1
      vim.g.db_ui_win_position = "left"
      vim.g.db_ui_winwidth = 35
    end,
  },
}
