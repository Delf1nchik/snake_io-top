import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { Agent } from 'node:http'
import { defineConfig } from 'vite'

// Vite proxy should reuse its Rails connection; otherwise every polling request
// pays for a new TCP socket and Chrome reports hundreds of milliseconds stalled.
const apiProxyAgent = new Agent({ keepAlive: true, maxSockets: 16, maxFreeSockets: 8 })

export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: {
    proxy: {
      '/cable': { target: 'ws://127.0.0.1:3000', ws: true },
      '/api': {
        target: 'http://127.0.0.1:3000',
        changeOrigin: true,
        agent: apiProxyAgent,
      },
    },
  },
})
