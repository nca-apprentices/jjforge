import { defineConfig } from "orval";

export default defineConfig({
  api: {
    input: "../../../../contracts/openapi.yaml",
    output: {
      target: "src/contract.gen.ts",
      client: "react-query",
      httpClient: "fetch",
      override: {
        mutator: {
          path: "src/custom-fetch.ts",
          name: "customFetch",
        },
        fetch: {
          forceSuccessResponse: true,
        },
      },
    },
  },
});
