# Go workspace tools

Use gopls MCP when available. Start with `go_workspace` to identify the relevant
module or workspace. Use `go_search` to find symbols, `go_file_context` to see
same-package dependencies, and `go_package_api` to inspect exported APIs.

Before changing a symbol's definition, use `go_symbol_references` where callers
may be affected. After editing Go files, run `go_diagnostics` on those files
and test the affected packages. Use `go_vulncheck` when evaluating dependency
changes or investigating a security issue.

Use the repository's normal commands when gopls MCP is unavailable.
