import { describe, expect, it } from 'vitest'
import { render, screen } from '@testing-library/react'
import {
  DeliveryStatusBadge,
  AttemptStatusBadge,
  EndpointStatusBadge,
} from '@/components/status-badge'

describe('status badges', () => {
  it('always pairs delivery status with readable text, never color alone', () => {
    render(<DeliveryStatusBadge status="failed" />)
    expect(screen.getByText('Failed')).toBeInTheDocument()
  })

  it('labels every delivery status distinctly', () => {
    const { rerender } = render(<DeliveryStatusBadge status="delivered" />)
    expect(screen.getByText('Delivered')).toBeInTheDocument()
    rerender(<DeliveryStatusBadge status="retrying" />)
    expect(screen.getByText('Retrying')).toBeInTheDocument()
    rerender(<DeliveryStatusBadge status="pending" />)
    expect(screen.getByText('Pending')).toBeInTheDocument()
  })

  it('labels attempt status', () => {
    render(<AttemptStatusBadge status="succeeded" />)
    expect(screen.getByText('Succeeded')).toBeInTheDocument()
  })

  it('labels endpoint active state', () => {
    const { rerender } = render(<EndpointStatusBadge active={true} />)
    expect(screen.getByText('Active')).toBeInTheDocument()
    rerender(<EndpointStatusBadge active={false} />)
    expect(screen.getByText('Disabled')).toBeInTheDocument()
  })
})
