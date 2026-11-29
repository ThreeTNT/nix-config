import { Plugin } from "@opencode/plugin"

const pad = (n: number) => String(n).padStart(2, "0")

const stamp = (d: Date) => {
  const offset = -d.getTimezoneOffset()
  const sign = offset >= 0 ? "+" : "-"
  const tz = `${sign}${pad(Math.floor(Math.abs(offset) / 60))}:${pad(Math.abs(offset) % 60)}`
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())} ${tz}`
}

export default Plugin.define({
  id: "user-message-timestamp",
  setup: async (ctx) => {
    await ctx.session.hook("prompt", (event) => {
      event.prompt.text = `[${stamp(new Date())}] ${event.prompt.text}`
    })
  },
})
