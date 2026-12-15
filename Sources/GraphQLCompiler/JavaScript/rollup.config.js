import { nodeResolve } from "@rollup/plugin-node-resolve";
import replace from "@rollup/plugin-replace";
import terser from "@rollup/plugin-terser";

/** @type {import('rollup').RollupOptions} */
const options = {
  input: "dist/tsc/index.js",
  output: {
    file: "dist/ApolloCodegenFrontend.bundle.js",
    format: "iife",
    name: "ApolloCodegenFrontend",
    sourcemap: false,
  },
  plugins: [
    nodeResolve({
      modulesOnly: true,
      dedupe: ["graphql"],
    }),
    replace({
      preventAssignment: true,
      "globalThis.process.env.NODE_ENV": JSON.stringify("production"),
    }),
    terser({
      keep_classnames: true,
    }),
  ],
};

export default options;
