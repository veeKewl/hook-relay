import { createBrowserRouter } from 'react-router'
import { RootLayout } from '@/routes/root-layout'
import { HomePage } from '@/routes/home-page'

export const router = createBrowserRouter([
  {
    path: '/',
    element: <RootLayout />,
    children: [{ index: true, element: <HomePage /> }],
  },
])
