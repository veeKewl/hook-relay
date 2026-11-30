import { create } from 'zustand'
import { persist } from 'zustand/middleware'

interface UiState {
  /** Cross-page application filter (Endpoints, Events, Deliveries all read this). */
  selectedApplicationId: string | null
  setSelectedApplicationId: (id: string | null) => void
  /** Mobile-only sidebar sheet; never persisted. */
  mobileNavOpen: boolean
  setMobileNavOpen: (open: boolean) => void
}

export const useUiStore = create<UiState>()(
  persist(
    (set) => ({
      selectedApplicationId: null,
      setSelectedApplicationId: (id) => set({ selectedApplicationId: id }),
      mobileNavOpen: false,
      setMobileNavOpen: (open) => set({ mobileNavOpen: open }),
    }),
    {
      name: 'hookrelay:ui',
      partialize: (state) => ({ selectedApplicationId: state.selectedApplicationId }),
    },
  ),
)
