import { RouterProvider } from 'react-router'
import { demoRouter } from '@/routes/demo-router'

export function App() {
  return <RouterProvider router={demoRouter} />
}
