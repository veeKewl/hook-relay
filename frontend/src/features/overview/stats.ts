export function formatSuccessRate(percent: number | null) {
  return percent === null ? 'Unavailable' : `${Math.round(percent * 10) / 10}%`
}

export function formatResponseTime(milliseconds: number | null) {
  return milliseconds === null ? 'Unavailable' : `${Math.round(milliseconds)} ms`
}
