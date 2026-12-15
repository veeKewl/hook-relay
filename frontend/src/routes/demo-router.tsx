import { createBrowserRouter } from 'react-router'
import { DemoDashboard } from '@/features/demo/demo-dashboard'

export const demoRouter = createBrowserRouter([
  { path: '/deliveries/:deliveryId', element: <DemoDashboard /> },
  { path: '*', element: <DemoDashboard /> },
])
