import { describe, expect, it } from 'vitest'
import { render, screen } from '@testing-library/react'
import { HomePage } from './home-page'

describe('HomePage', () => {
  it('renders the product name and a ready placeholder', () => {
    render(<HomePage />)

    expect(screen.getByRole('heading', { name: /hookrelay/i })).toBeInTheDocument()
    expect(screen.getByText(/project initialization/i)).toBeInTheDocument()
    expect(screen.getByRole('button', { name: /test component setup/i })).toBeInTheDocument()
  })
})
