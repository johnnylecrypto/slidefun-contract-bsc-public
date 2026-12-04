import path from "node:path";
import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

export default defineConfig({
  plugins: [react()],
  resolve: {
    alias: {
      "@abi": path.resolve(__dirname, "../../abi"),
      "@deployments": path.resolve(__dirname, "../../deployments"),
    },
  },
  server: {
    port: 5173,
    // Allow ngrok / tunnel hosts so wallet extensions can inject over HTTPS
    allowedHosts: true,
    fs: {
      allow: [path.resolve(__dirname, "../..")],
    },
  },
});
