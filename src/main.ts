import { createApp } from 'vue'
import { createPinia } from 'pinia'
import App from './App.vue'
import router from './router'
import './styles/main.css'
import { initPwa } from './utils/pwa'
import { inject } from '@vercel/analytics'

const app = createApp(App)
app.use(createPinia())
app.use(router)
app.mount('#app')
initPwa()
inject()
