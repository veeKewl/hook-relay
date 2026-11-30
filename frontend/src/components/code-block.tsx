import { Highlight, themes, type Language } from 'prism-react-renderer'
import { useTheme } from 'next-themes'
import { cn } from '@/lib/utils'
import { CopyButton } from '@/components/copy-button'

export function CodeBlock({
  code,
  language = 'bash',
  className,
}: {
  code: string
  language?: Language
  className?: string
}) {
  const { resolvedTheme } = useTheme()

  return (
    <div className={cn('relative', className)}>
      <div className="absolute right-2 top-2">
        <CopyButton value={code} label="Copy code" />
      </div>
      <Highlight
        code={code.trim()}
        language={language}
        theme={resolvedTheme === 'dark' ? themes.vsDark : themes.github}
      >
        {({ className: prismClassName, style, tokens, getLineProps, getTokenProps }) => (
          <pre
            className={cn(
              'overflow-x-auto rounded-md border border-border p-3 pr-10 font-mono text-xs leading-relaxed',
              prismClassName,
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
    </div>
  )
}
