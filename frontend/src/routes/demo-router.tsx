import { createBrowserRouter, createHashRouter } from 'react-router'
import { DemoDashboard } from '@/features/demo/demo-dashboard'

// A static project site serves index.html at its base URL. Route fragments
// keep direct links and reloads on that document.
const createDemoRouter =
  import.meta.env.BASE_URL === '/' ? createBrowserRouter : createHashRouter

export const demoRouter = createDemoRouter([
  { path: '/deliveries/:deliveryId', element: <DemoDashboard /> },
  { path: '*', element: <DemoDashboard /> },
])
