import { Highlight, themes } from 'prism-react-renderer'
import { useTheme } from 'next-themes'
import { cn } from '@/lib/utils'

export function JsonViewer({ value, className }: { value: unknown; className?: string }) {
  const { resolvedTheme } = useTheme()
  const code = typeof value === 'string' ? value : JSON.stringify(value, null, 2)

  return (
    <Highlight
      code={code}
      language="json"
      theme={resolvedTheme === 'dark' ? themes.vsDark : themes.github}
    >
      {({ className: prismClassName, style, tokens, getLineProps, getTokenProps }) => (
        <pre
          className={cn(
            'overflow-x-auto rounded-md border border-border p-3 font-mono text-xs leading-relaxed',
            prismClassName,
            className,
          )}
          style={{ ...style, background: 'var(--muted)' }}
        >
          {tokens.map((line, i) => (
            <div key={i} {...getLineProps({ line })}>
              {line.map((token, key) => (
                <span key={key} {...getTokenProps({ token })} />
              ))}
            </div>
          ))}
        </pre>
      )}
    </Highlight>
  )
}
