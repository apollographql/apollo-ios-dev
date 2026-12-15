# apollo-ios-codegen

Code generation engine that compiles GraphQL schemas and operations into Swift types.

## Modules

- **ApolloCodegenLib** (`Sources/ApolloCodegenLib/`) — Main code generation library and public API.
- **GraphQLCompiler** (`Sources/GraphQLCompiler/`) — JavaScript-bridged GraphQL frontend using JavaScriptCore.
- **IR** (`Sources/IR/`) — Intermediate representation for GraphQL operations and schema types.
- **CodegenCLI** (`Sources/CodegenCLI/`) — CLI command definitions (generate, fetch-schema, init, generate-operation-manifest).
- **apollo-ios-cli** (`Sources/apollo-ios-cli/`) — CLI executable entry point.
- **TemplateString** (`Sources/TemplateString/`) — String templating engine for code rendering.
- **Utilities** (`Sources/Utilities/`) — Shared utilities (concurrent collections, LinkedList).

## Architecture

### Code Generation Pipeline
1. **Frontend** — `GraphQLJSFrontend` bridges to a TypeScript GraphQL compiler via JavaScriptCore to parse and validate schemas/operations, producing a `CompilationResult`.
2. **IR Building** — `IRBuilder` transforms the compilation result into a Swift intermediate representation (`IR.Operation`, `IR.NamedFragment`, `IR.SelectionSet`, etc.).
3. **File Generation** — Plugin-style `FileGenerator` types render Swift code from IR using `TemplateString`. Generators exist for objects, interfaces, unions, enums, input objects, custom scalars, operations, fragments, and mocks.
4. **Output** — Generated files are written according to `ApolloCodegenConfiguration`.

### Key Types
- `ApolloCodegen.build()` — Main entry point (async)
- `ApolloCodegenConfiguration` — Root configuration (Codable, Sendable)
- `IRBuilder` — Converts compilation results to IR
- `FileGenerator` conformers — One per generated file type (`FileGenerator` is a protocol)

### CLI Commands
Defined in `Sources/CodegenCLI/Commands/`:
- `Generate` — Run code generation
- `FetchSchema` — Download schema via introspection
- `Initialize` — Create initial configuration file
- `GenerateOperationManifest` — Create persisted queries manifest

### JavaScript Frontend (`Sources/GraphQLCompiler/JavaScript/`)
- `npm run build` runs `tsc` (TypeScript 7) into `dist/tsc/`, then rollup bundles that JS (node-resolve, replace, terser) into `dist/ApolloCodegenFrontend.bundle.js`. `auto_rollup.sh` wraps the bundle into the committed `ApolloCodegenFrontendBundle.swift`; CI fails if the committed bundle or `package-lock.json` differ from a fresh run. CI builds with the Node version pinned in the root `.mise.toml`; that file is not part of the subtree, so upstream sees only the `engines` range.
- `npm test` type-checks the tests with `tsc -p tsconfig.test.json`, then runs them with vitest (globals enabled, so tests use `describe`/`it`/`expect` without imports).
- TypeScript 7's npm package has no stable JS compiler API, so tools that call it (`@rollup/plugin-typescript`, `ts-jest`) fail with it. Keep `tsc` as the only consumer of `typescript` unless those tools gain TypeScript 7 support.

## Testing
This package declares no `testTarget`, so `swift test` finds nothing to run. Tests live in the parent `apollo-ios-dev` repo — use the `ApolloCodegenTests` scheme with `Apollo-CodegenTestPlan`.

## Dependencies
- InflectorKit (pluralization), swift-collections (OrderedCollections), swift-argument-parser (CLI)
