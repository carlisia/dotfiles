-- [nvim-lspconfig/doc/configs.md at master · neovim/nvim-lspconfig](https://github.com/neovim/nvim-lspconfig/blob/master/doc/configs.md)
local configs = require "nvchad.configs.lspconfig"

local servers = {}

-- Clone `configs.capabilities` so it's not mutated, because Lua tables are reference-based:
local base_capabilities = vim.deepcopy(configs.capabilities)
-- Helper to optionally extend capabilities per server
local function with_capabilities(custom)
  return vim.tbl_deep_extend("force", {}, base_capabilities, custom or {})
end

-- https://github.com/golang/tools/blob/3e76cae71578160dca62d1cab42a715ef960c892/gopls/doc/settings.md
-- https://github.com/golang/tools/blob/master/gopls/doc/vim.md
require("go").setup(require("configs.go_plugins").govim)
servers["gopls"] = vim.tbl_deep_extend("force", require("go.lsp").config(), {
  settings = {
    gopls = {
      directoryFilters = {
        "-node_modules",
      },
      expandWorkspaceToModule = true,
      -- Suggest only packages the file already imports; unimported ones flood the menu.
      completeUnimported = false,
    },
  },
})

servers["sqlls"] = {
  filetypes = { "sql", "mysql", "plsql" },
}

servers["yamlls"] = {
  settings = {
    yaml = {
      schemas = {
        ["https://raw.githubusercontent.com/kedro-org/kedro/develop/static/jsonschema/kedro-catalog-0.17.json"] = "conf/**/*catalog*",
        ["https://json.schemastore.org/github-workflow.json"] = "/.github/workflows/*",
      },
    },
  },
}

servers["jsonls"] = {
  settings = {
    json = {
      schemas = {
        {
          fileMatch = { "package.json" },
          url = "https://json.schemastore.org/package.json",
        },
      },
      validate = { enable = true },
    },
  },
}

servers["marksman"] = {
  filetypes = { "markdown", "md", "mdx" },
  capabilities = with_capabilities {
    workspace = {
      didChangeWatchedFiles = {
        dynamicRegistration = true,
      },
    },
    textDocument = {
      foldingRange = {
        dynamicRegistration = false,
        lineFoldingOnly = true,
      },
    },
  },
}

servers["taplo"] = {}

-- https://docs.basedpyright.com/latest/configuration/language-server-settings/
servers["basedpyright"] = {
  settings = {
    basedpyright = {
      analysis = {
        typeCheckingMode = "standard",
        inlayHints = {
          variableTypes = true,
          callArgumentNames = true,
          functionReturnTypes = true,
          genericTypes = false,
        },
      },
    },
  },
}

servers["fish_lsp"] = {
  filetypes = { "fish" },
}

servers["lua_ls"] = {
  settings = {
    Lua = {
      hint = {
        enable = true,
        paramName = "All",
        paramType = true,
        setType = true,
        arrayIndex = "Auto",
        semicolon = "Disable",
      },
    },
  },
}

-- Neovim 0.10 ships neither vim.lsp.config nor vim.lsp.enable, so calling
-- them there fails with "attempt to call field 'config' (a nil value)" and
-- every server is skipped. Fall back to the older nvim-lspconfig setup call.
local has_lsp_config = vim.fn.has "nvim-0.11" == 1

-- Use new vim.lsp.config API for Neovim 0.11+
for name, opts in pairs(servers) do
  opts.on_init = configs.on_init
  opts.capabilities = opts.capabilities or base_capabilities

  local ok, err = pcall(function()
    if has_lsp_config then
      vim.lsp.config(name, opts)
      vim.lsp.enable(name)
    else
      require("lspconfig")[name].setup(opts)
    end
  end)

  if not ok then
    vim.notify("Failed to setup LSP '" .. name .. "': " .. tostring(err), vim.log.levels.WARN)
  end
end
