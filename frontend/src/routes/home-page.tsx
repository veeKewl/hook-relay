import { Webhook } from 'lucide-react'
import { Button } from '@/components/ui/button'
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card'
import { Badge } from '@/components/ui/badge'
import { toast } from 'sonner'

export function HomePage() {
  return (
    <main className="mx-auto flex min-h-svh max-w-2xl flex-col items-center justify-center gap-6 px-6 py-16 text-center">
      <div className="flex items-center gap-2">
        <Webhook className="size-8" />
        <h1 className="text-3xl font-semibold tracking-tight">HookRelay</h1>
      </div>

      <p className="text-muted-foreground">
        A developer-focused webhook delivery and monitoring platform.
        Publish events, deliver them reliably to subscribed endpoints, and
        investigate every delivery along the way.
      </p>

      <Card className="w-full text-left">
        <CardHeader>
          <CardTitle>Frontend foundation</CardTitle>
          <CardDescription>
            React, TypeScript, Tailwind CSS, and shadcn/ui are wired up and
            ready for feature development.
          </CardDescription>
        </CardHeader>
        <CardContent className="flex items-center justify-between gap-4">
          <Badge variant="secondary">Phase 0 &middot; Project initialization</Badge>
          <Button onClick={() => toast.success('Frontend foundation is ready.')}>
            Test component setup
          </Button>
        </CardContent>
      </Card>
    </main>
  )
}
