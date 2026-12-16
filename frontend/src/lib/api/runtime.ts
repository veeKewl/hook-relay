export function isOperatorBuild() {
  return import.meta.env.VITE_HOOKRELAY_MODE === 'operator'
}

export const operatorSessionExpired = 'hookrelay:operator-session-expired'
