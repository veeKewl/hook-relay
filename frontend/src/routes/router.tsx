import { createBrowserRouter } from 'react-router'
import { ProductionErrorBoundary } from '@/routes/production-error-boundary'
import { RootLayout } from '@/routes/root-layout'
import { OverviewPage } from '@/features/overview/overview-page'
import { ApplicationsPage } from '@/features/applications/applications-page'
import { EndpointsPage } from '@/features/endpoints/endpoints-page'
import { EventsPage } from '@/features/events/events-page'
import { DeliveriesPage } from '@/features/deliveries/deliveries-page'
import { FailedDeliveriesPage } from '@/features/failed-deliveries/failed-deliveries-page'
import { ApiKeysPage } from '@/features/api-keys/api-keys-page'
import { DocumentationPage } from '@/features/documentation/documentation-page'
import { SettingsPage } from '@/features/settings/settings-page'

export const router = createBrowserRouter([
  {
    path: '/',
    element: <RootLayout />,
    errorElement: <ProductionErrorBoundary />,
    children: [
      { index: true, element: <OverviewPage /> },
      { path: 'applications', element: <ApplicationsPage /> },
      { path: 'endpoints', element: <EndpointsPage /> },
      { path: 'events', element: <EventsPage /> },
      { path: 'deliveries', element: <DeliveriesPage /> },
      { path: 'failed-deliveries', element: <FailedDeliveriesPage /> },
      { path: 'api-keys', element: <ApiKeysPage /> },
      { path: 'docs', element: <DocumentationPage /> },
      { path: 'settings', element: <SettingsPage /> },
    ],
  },
])
