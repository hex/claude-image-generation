// ABOUTME: Registers the generate tool, which runs scripts/run-all.sh from a typed input
// ABOUTME: and answers with the files it saved; the defaults come from the plugin's /config rows.

import type { Register } from 'claude-code'

import { buildRun } from './argv'

const TOOL = 'mcp__claude-image-generation__generate'
// run-all.sh can wait on a slow provider for minutes and then hold a 45 s retry offer open;
// ten minutes is the most $.process.run allows.
const RUN_TIMEOUT_MS = 600_000

const DESCRIPTION = `Generate or edit images with Gemini, OpenAI, xAI and OpenRouter in parallel. \
Each provider saves <outputBase>-<provider>.png; the result lists the files that exist. \
Nothing is overwritten: the call is refused when any of those files already exists. \
Omit providers and outputBase to use the person's /config defaults. \
Providers: gemini (gemini-nano-banana-3, Google's flagship, many reference images), \
openai (gpt-image-2.6-sunburst, text rendering, transparent backgrounds), \
xai (grok-imagine-image-2.0, prompt revision, per-image pricing), \
openrouter (google/gemini-nano-banana-3 by default, opt-in). \
Pass inputImages to edit instead of generate. aspectRatio (W:H) and size (1K, 2K or 4K) apply to every provider. \
gemini, openai and xai fail before they are paid when their model does not draw the ratio or takes no size; \
openrouter checks google/ and x-ai/ models the same way and sends any other model's ratio and size unchecked, \
the size as resolution to an openai/ model. xai draws 2K for 4K, and keeps the input's shape on a single-image edit.`

const INPUT_SCHEMA = {
  type: 'object',
  properties: {
    prompt: { type: 'string', description: 'What to draw, or how to change the input images.' },
    providers: {
      type: 'array',
      items: { type: 'string', enum: ['gemini', 'openai', 'xai', 'openrouter'] },
      description: 'Which providers to run; omitted, the configured default.',
    },
    outputBase: {
      type: 'string',
      description: 'Path without extension, e.g. "art/hero"; omitted, <configured dir>/image-<timestamp>.',
    },
    inputImages: { type: 'array', items: { type: 'string' }, description: 'PNG, JPEG, WebP or GIF files to edit; switches to edit mode.' },
    aspectRatio: { type: 'string', description: 'W:H such as 16:9, for every provider; omitted, each provider\'s default.' },
    size: { type: 'string', enum: ['1K', '2K', '4K'], description: 'Size tier for every provider; omitted, each provider\'s default.' },
  },
  required: ['prompt'],
  additionalProperties: false,
}

export const register: Register = (on, options) => {
  const defaults = {
    defaultProviders: stringOption(options, 'defaultProviders'),
    outputDir: stringOption(options, 'outputDir'),
    display: stringOption(options, 'display'),
  }

  on('session.start', async ($, e, next) => {
    await $.tool.register({ name: 'generate', description: DESCRIPTION, inputSchema: INPUT_SCHEMA })
    return next(e)
  })

  on('tool.call', { tool: TOOL }, async ($, e) => {
    const run = buildRun(e, defaults, $.plugin.root, timestamp(await $.clock.now()))
    if ('error' in run) return { deny: run.error }

    // Nothing is ever overwritten, so a taken path refuses the whole call before any provider is
    // paid. stat describes a symlink itself, a dangling one too, where exists would follow it and
    // say no; it rejects only where there is nothing a provider could overwrite.
    const taken: string[] = []
    for (const path of run.outputs) {
      if (await $.fs.stat(path).then(() => true, () => false)) taken.push(path)
    }
    if (taken.length > 0) {
      return { deny: [...taken.map(path => `${path} already exists`), 'nothing is overwritten; choose another outputBase'].join('\n') }
    }

    // Outside a tmux pane the providers draw inline images to /dev/tty, which is Claude Code's own screen.
    // An IMAGE_DISPLAY already in Claude Code's environment beats the /config row, as it does for
    // the scripts run by hand; the env given here would otherwise be laid over it.
    const display = (await $.env.get('IMAGE_DISPLAY')) ?? defaults.display
    // The run's Tack board is the session's, named after its project, and $.process.run tells a child
    // neither. display.sh reads an empty one as unset.
    const { CLAUDE_CODE_SESSION_ID = '', CLAUDE_PROJECT_DIR = '' } = await $.process.hookEnv()
    const { exitCode, stdout, stderr } = await $.process.run(run.argv, {
      timeoutMs: RUN_TIMEOUT_MS,
      env: { DISPLAY_IMAGE_TARGET: '/dev/null', IMAGE_DISPLAY: display, CLAUDE_CODE_SESSION_ID, CLAUDE_PROJECT_DIR },
    })

    // Every path was free before the run, so a file there now is one this run saved.
    const saved: string[] = []
    const missing: string[] = []
    for (const path of run.outputs) {
      ;((await $.fs.exists(path)) ? saved : missing).push(path)
    }
    const lines = [
      ...saved.map(path => `saved ${path}`),
      ...missing.map(path => `missing ${path}`),
      `run-all.sh exited ${exitCode}`,
    ]
    if (stdout.trim() !== '') lines.push('', stdout.trim())
    if (stderr.trim() !== '') lines.push('', 'stderr:', stderr.trim())
    const text = lines.join('\n')
    if (saved.length === 0) return { deny: text }
    return { result: text }
  })
}

// plugin.json declares these fields as strings with defaults, so the engine always fills them in.
function stringOption(options: Parameters<Register>[1], field: string): string {
  const value = options[field]
  if (typeof value !== 'string') throw new Error(`option ${field} should be a string from plugin.json userConfig, got ${JSON.stringify(value)}`)
  return value
}

function timestamp(ms: number): string {
  const d = new Date(ms)
  const pad = (n: number) => String(n).padStart(2, '0')
  return `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}-${pad(d.getHours())}${pad(d.getMinutes())}${pad(d.getSeconds())}`
}
