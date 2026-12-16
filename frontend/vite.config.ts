import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { Agent } from 'node:http'
import { defineConfig } from 'vite'

const apiProxyAgent = new Agent({ keepAlive: true, maxSockets: 16, maxFreeSockets: 8 })
const codespace = process.env.CODESPACE_NAME
const domain = process.env.GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN ?? 'app.github.dev'

export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: {
    allowedHosts: codespace ? [`${codespace}-5173.${domain}`] : [],
    proxy: {
      '/cable': { target: 'ws://127.0.0.1:3000', ws: true, changeOrigin: true },
      '/api': {
        target: 'http://127.0.0.1:3000',
        changeOrigin: true,
        agent: apiProxyAgent,
      },
    },
  },
})
