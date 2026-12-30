import type { Register } from 'claude-code'

type Message = { image: string; note: string }

const POLL_MS = 1000

const isMessage = (value: unknown): value is Message =>
  typeof value === 'object' &&
  value !== null &&
  'image' in value &&
  typeof value.image === 'string' &&
  'note' in value &&
  typeof value.note === 'string'

const promptFor = ({ image, note }: Message) =>
  [note.trim(), `Screenshot: ${image}`].filter(Boolean).join('\n\n')

export const register: Register = on => {
  const inFlight = new Set<string>()

  on('session.start', async ($, e, next) => {
    const home = await $.env.get('HOME')

    if (!home) {
      return next(e)
    }

    const root = `${home}/.claude/snip`

    const deliver = async (folder: string, name: string) => {
      const id = name.replace(/\.(json|taken)$/, '')

      if (inFlight.has(id)) {
        return
      }

      inFlight.add(id)

      const taken = `${folder}/${id}.taken`

      if (name.endsWith('.json')) {
        await $.fs.rename(`${folder}/${name}`, taken)
      }

      const message: unknown = JSON.parse(await $.fs.read(taken))

      if (!isMessage(message) || !message.image.startsWith(`${root}/shots/`)) {
        await $.fs.remove(taken)
        $.ui.toast('Snip: ignored a message it could not read')

        return
      }

      const result = await $.prompt.submit({
        text: promptFor(message),
        asUser: true,
      })

      await $.fs.remove(taken)

      if (result.drop !== undefined) {
        $.ui.toast(`Snip: the screenshot was not sent (${result.drop})`)
      }
    }

    const poll = async () => {
      const folder = `${root}/inbox/${await $.session.id()}`

      if (!(await $.fs.exists(folder))) {
        return
      }

      const entries = await $.fs.list(folder)

      for (const entry of entries) {
        if (entry.kind === 'file' && /\.(json|taken)$/.test(entry.name)) {
          void deliver(folder, entry.name).catch(error =>
            $.ui.toast(`Snip: ${String(error)}`),
          )
        }
      }
    }

    $.clock.every(POLL_MS, () => {
      void poll().catch(() => undefined)
    })

    return next(e)
  })
}
