import { expect, mock, test } from 'claude-code/testing'

const HOME = '/Users/me'
const FOLDER = `${HOME}/.claude/snip/inbox/session-1`
const SHOT = `${HOME}/.claude/snip/shots/snip-1.png`

const run = async ($: any, on: any, body: string) => {
  const files = new Map([[`${FOLDER}/one.json`, body]])
  const prompts: { text: string; asUser?: true }[] = []
  const clock = mock.clock(on)

  mock.env(on, { HOME })
  on('session.start', (_: unknown, e: { cwd: string }) => ({ cwd: e.cwd }))
  on('session.id', () => ({ value: 'session-1' }))
  on('fs.exists', () => ({ value: true }))
  on('fs.list', () => ({
    value: [...files.keys()].map(path => ({
      name: path.split('/').pop(),
      kind: 'file',
      size: 1,
      mtimeMs: 0,
      isLink: false,
    })),
  }))
  on('fs.read', (_: unknown, e: { path: string }) => ({
    value: files.get(e.path),
  }))
  on('fs.rename', (_: unknown, e: { from: string; to: string }) => {
    files.set(e.to, files.get(e.from) ?? '')
    files.delete(e.from)

    return { value: undefined }
  })
  on('fs.remove', (_: unknown, e: { path: string }) => {
    files.delete(e.path)

    return { value: undefined }
  })
  on('ui.toast', () => ({ value: undefined }))
  on('prompt.submit', (_: unknown, e: { text: string }) => {
    prompts.push(e)

    return { text: e.text }
  })

  await $.session.start({ cwd: '/', surface: 'desktop', isInteractive: true })
  await clock.advance(1000)
  await clock.advance(1000)
  await clock.advance(1000)

  return { files, prompts }
}

test('a snip is submitted once and cleared', async ($, on) => {
  const { files, prompts } = await run(
    $,
    on,
    JSON.stringify({ image: SHOT, note: 'Fix this' }),
  )

  expect(prompts.map(prompt => prompt.text)).toEqual([
    `Fix this\n\nScreenshot: ${SHOT}`,
  ])
  expect(files.size).toBe(0)
})

test('an image outside the shots folder is refused', async ($, on) => {
  const { files, prompts } = await run(
    $,
    on,
    JSON.stringify({ image: '/etc/passwd', note: '' }),
  )

  expect(prompts.length).toBe(0)
  expect(files.size).toBe(0)
})
