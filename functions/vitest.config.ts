import { defineConfig } from "vitest/config";

// Default run excludes the rules test (needs the Firestore emulator + Java).
export default defineConfig({
  test: { include: ["src/**/*.test.ts"] },
});
