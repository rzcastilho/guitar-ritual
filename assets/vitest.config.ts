import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    environment: "happy-dom",
    globals: true,
    include: ["js/**/*.test.ts", "test/**/*.test.ts"],
    passWithNoTests: true,
  },
});
