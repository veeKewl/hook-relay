import {
  Area,
  AreaChart,
  CartesianGrid,
  ResponsiveContainer,
  Tooltip,
  XAxis,
} from 'recharts'
import type { Metrics } from './schemas'

export function DeliveryVolumeChart({ data }: { data: Metrics['daily'] }) {
  return (
    <div className="h-64 w-full">
      <ResponsiveContainer width="100%" height="100%">
        <AreaChart data={data} margin={{ top: 8, right: 16, bottom: 0, left: 20 }}>
          <defs>
            <linearGradient id="delivered-fill" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="var(--primary)" stopOpacity={0.25} />
              <stop offset="100%" stopColor="var(--primary)" stopOpacity={0} />
            </linearGradient>
            <linearGradient id="failed-fill" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="var(--destructive)" stopOpacity={0.2} />
              <stop offset="100%" stopColor="var(--destructive)" stopOpacity={0} />
            </linearGradient>
          </defs>
          <CartesianGrid vertical={false} stroke="var(--border)" />
          <XAxis
            dataKey="date"
            tickLine={false}
            axisLine={false}
            tick={{ fill: 'var(--muted-foreground)', fontSize: 11 }}
            interval={Math.ceil(data.length / 7)}
          />
          <Tooltip
            cursor={{ stroke: 'var(--border)' }}
            contentStyle={{
              background: 'var(--popover)',
              border: '1px solid var(--border)',
              borderRadius: 8,
              fontSize: 12,
              color: 'var(--popover-foreground)',
            }}
          />
          <Area
            type="monotone"
            dataKey="total_deliveries"
            name="Total deliveries"
            stroke="var(--primary)"
            strokeWidth={2}
            fill="url(#delivered-fill)"
          />
          <Area
            type="monotone"
            dataKey="failed_deliveries"
            name="Terminal failures"
            stroke="var(--destructive)"
            strokeWidth={2}
            fill="url(#failed-fill)"
          />
        </AreaChart>
      </ResponsiveContainer>
    </div>
  )
}
