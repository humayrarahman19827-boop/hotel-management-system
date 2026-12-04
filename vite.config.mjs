import { defineConfig, loadEnv } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'
import { demoApi } from './server/demo.mjs'

export default defineConfig(({ command, mode }) => {
  const env = loadEnv(mode, process.cwd())
  const demo = command === 'serve' && !env.VITE_SUPABASE_URL
  return { plugins: [react(), tailwindcss(), ...(demo ? [demoApi()] : [])] }
})