export function LogoMark({ className }: { className?: string }) {
  return (
    <svg
      viewBox="0 0 28 28"
      className={className}
      fill="none"
      xmlns="http://www.w3.org/2000/svg"
      aria-hidden="true"
    >
      <rect
        x="2"
        y="6"
        width="14"
        height="14"
        rx="5"
        stroke="currentColor"
        strokeWidth="2.25"
      />
      <rect
        x="12"
        y="8"
        width="14"
        height="14"
        rx="5"
        fill="currentColor"
        className="text-primary"
      />
    </svg>
  )
}
