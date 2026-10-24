/**
 * OpenAI Realtime composable and adapter utilities.
 *
 * Provides a Vue composable useOpenAIRealtime() that manages an OpenAI
 * RealtimeAgent session with reactive state and automatic cleanup.
 *
 * Also exports utility functions for converting the shared Tools interface
 * into OpenAI Realtime SDK tool[] format (JSON Schema → Zod conversion).
 */

import { ref, readonly, onUnmounted } from 'vue'
import { RealtimeAgent, RealtimeSession, tool } from '@openai/agents-realtime'
import { z } from 'zod'
import type { Tools, ToolParameter, LiveSession } from './tools'

// ============================================================================
// Zod conversion utilities
// ============================================================================

/** JSON Schema property shape we expect from tool definitions. */
interface JsonSchemaProp {
  type?: string
  description?: string
  [key: string]: unknown
}

/** Convert a JSON Schema property to a Zod type. */
export function jsonSchemaPropertyToZod(
  prop: JsonSchemaProp,
  isRequired: boolean
): z.ZodTypeAny {
  let zodType: z.ZodTypeAny = z.unknown()
  const type: string | undefined = prop.type
  if (type === 'string') zodType = z.string()
  else if (type === 'integer' || type === 'number') zodType = z.number()
  else if (type === 'boolean') zodType = z.boolean()

  if (typeof prop.description === 'string')
    zodType = zodType.describe(prop.description)
  if (!isRequired) zodType = zodType.nullable().optional()
  return zodType
}

/** Convert a ToolDefinition's ToolParameter to a Zod schema for OpenAI Realtime. */
export function toolParamToZod(
  param: ToolParameter
): z.ZodObject<Record<string, z.ZodTypeAny>> {
  const shape: Record<string, z.ZodTypeAny> = {}
  const required = new Set(param.required ?? [])
  for (const [key, prop] of Object.entries(param.properties ?? {})) {
    shape[key] = jsonSchemaPropertyToZod(
      prop as JsonSchemaProp,
      required.has(key)
    )
  }
  return z.object(shape)
}

/** Convert a Tools instance to OpenAI Realtime tool[] format. */
export async function toolsToRealtimeTools(
  tools: Tools
): Promise<ReturnType<typeof tool>[]> {
  const defs = await tools.getTools()
  return defs.map((def) => {
    const zodSchema = toolParamToZod(def.parameters)
    const execute = async (args: Record<string, unknown>) => {
      return tools.invokeTool(def.name, args)
    }
    const t = tool({
      name: def.name,
      description: def.description,
      parameters: zodSchema,
      execute,
    })
    // The SDK's tool object does not declare `execute`; this puts it there
    // for the caller that looks for it.
    ;(t as unknown as { execute: typeof execute }).execute = execute
    return t
  })
}

// ============================================================================
// Vue composable
// ============================================================================

// A tool call is told of as it starts, and whatever onToolCall returns for it
// -- an element it drew, or an id of its own -- is handed back with its
// result or its error, to say which call that was
export interface UseOpenAIRealtimeOptions<Handle = HTMLElement> {
  tools: Tools
  liveSession: LiveSession
  instructions?: string
  name?: string
  voice?: string
  model?: string
  onLevel?: (level: number) => void
  onTranscriptDelta?: (text: string) => void
  onTranscriptDone?: () => void
  onInputTranscript?: (text: string) => void
  onStatus?: (text: string) => void
  onToolCall?: (name: string, args: Record<string, unknown>) => Handle
  onToolResult?: (handle: Handle, result: string) => void
  onToolError?: (handle: Handle, error: string) => void
}

/**
 * Vue composable for OpenAI Realtime audio sessions.
 *
 * Returns reactive state and connect/disconnect/toggle methods.
 * Automatically disconnects when the component unmounts.
 */
/**
 * The tool call out of an agent_tool_start or agent_tool_end.
 *
 * The SDK types `details.toolCall` as `protocol.ToolCallItem`, a union whose
 * members carry `callId` and `id` -- not `arguments` and `itemId`, which is
 * what this file has always read. One of the two is wrong and only a live
 * session can say which: either the realtime transport really does hand over
 * an item with these fields and the published type is narrower than the
 * thing, or `itemId` has been `undefined` all along and every tool call has
 * been filed in the map under the same key.
 *
 * Asserted here rather than spread through four call sites, so that the
 * question is asked once and in writing. It was previously `any` at each of
 * them, which asked it nowhere.
 */
function made(details: { toolCall: unknown }): {
  arguments?: string
  itemId: string
} {
  return details.toolCall as { arguments?: string; itemId: string }
}

export function useOpenAIRealtime<Handle = HTMLElement>(
  options: UseOpenAIRealtimeOptions<Handle>
) {
  const connected = ref(false)
  const connecting = ref(false)
  const status = ref('')

  let currentSession: RealtimeSession | null = null
  let meterStream: MediaStream | null = null
  let meterContext: AudioContext | null = null
  let meterAnimFrame = 0

  function startMeter(stream: MediaStream) {
    const ctx = new AudioContext()
    const source = ctx.createMediaStreamSource(stream)
    const analyser = ctx.createAnalyser()
    analyser.fftSize = 256
    source.connect(analyser)
    meterContext = ctx

    const buf = new Float32Array(analyser.fftSize)
    function tick() {
      analyser.getFloatTimeDomainData(buf)
      let peak = 0
      for (let i = 0; i < buf.length; i++) {
        const abs = Math.abs(buf[i])
        if (abs > peak) peak = abs
      }
      options.onLevel!(peak)
      meterAnimFrame = requestAnimationFrame(tick)
    }
    meterAnimFrame = requestAnimationFrame(tick)
  }

  function stopMeter() {
    cancelAnimationFrame(meterAnimFrame)
    meterContext?.close()
    meterContext = null
    meterStream?.getTracks().forEach((t) => t.stop())
    meterStream = null
  }

  async function connect() {
    if (connected.value || connecting.value) return
    connecting.value = true
    status.value = 'Connecting tools...'

    try {
      if (options.tools.connect) {
        await options.tools.connect()
      }

      status.value = 'Discovering tools...'
      const realtimeTools = await toolsToRealtimeTools(options.tools)
      console.log(`[OpenAI Realtime] found ${realtimeTools.length} tools`)

      status.value = 'Fetching token...'
      const token = await options.liveSession.getEphemeralToken()

      const agent = new RealtimeAgent({
        name: options.name ?? 'voice-assistant',
        instructions:
          options.instructions ?? 'You are a helpful voice assistant.',
        voice: options.voice ?? 'cedar',
        tools: realtimeTools,
      })

      const session = new RealtimeSession(agent, {
        model: options.model ?? 'gpt-realtime-2.1',
      })

      session.on('error', (e: unknown) => {
        console.error('[OpenAI Realtime] session error:', e)
      })

      status.value = 'Connecting session...'
      await session.connect({ apiKey: token })

      // Wire up transcript and tool callbacks via transport events
      const toolCalls = new Map<string, Handle>()

      session.on('transport_event', (event) => {
        // The reply's words: the GA API's names, then the beta's
        if (
          (event.type === 'response.output_audio_transcript.delta' ||
            event.type === 'response.audio_transcript.delta') &&
          options.onTranscriptDelta
        ) {
          options.onTranscriptDelta(event.delta ?? '')
        } else if (
          (event.type === 'response.output_audio_transcript.done' ||
            event.type === 'response.audio_transcript.done') &&
          options.onTranscriptDone
        ) {
          options.onTranscriptDone()
        } else if (
          event.type ===
            'conversation.item.input_audio_transcription.completed' &&
          options.onInputTranscript
        ) {
          options.onInputTranscript(event.transcript ?? '')
        }
      })

      if (options.onToolCall) {
        session.on('agent_tool_start', (_ctx, _agent, t, details) => {
          const call = made(details)
          let args: Record<string, unknown> = {}
          try {
            args = JSON.parse(call.arguments || '{}')
          } catch {
            /* ignore */
          }
          toolCalls.set(call.itemId, options.onToolCall!(t.name, args))
        })
      }

      if (options.onToolResult || options.onToolError) {
        session.on('agent_tool_end', (_ctx, _agent, _t, result, details) => {
          const call = made(details)
          if (toolCalls.has(call.itemId) && options.onToolResult) {
            options.onToolResult(toolCalls.get(call.itemId) as Handle, result)
          }
          toolCalls.delete(call.itemId)
        })
      }

      if (options.onLevel) {
        try {
          meterStream = await navigator.mediaDevices.getUserMedia({
            audio: true,
          })
          startMeter(meterStream)
        } catch (e) {
          console.warn('[OpenAI Realtime] mic metering unavailable:', e)
        }
      }

      currentSession = session
      connecting.value = false
      connected.value = true
      status.value = 'Connected'
    } catch (error) {
      console.error('[OpenAI Realtime] connection failed:', error)
      connecting.value = false
      status.value = ''
      if (options.tools.disconnect) {
        try {
          await options.tools.disconnect()
        } catch {
          /* ignore */
        }
      }
    }
  }

  async function disconnect() {
    stopMeter()
    if (currentSession) {
      try {
        await currentSession.close()
      } catch (e) {
        console.error('[OpenAI Realtime] session close error:', e)
      }
      currentSession = null
    }
    if (options.tools.disconnect) {
      try {
        await options.tools.disconnect()
      } catch {
        /* ignore */
      }
    }
    connected.value = false
    connecting.value = false
    status.value = ''
  }

  async function toggle() {
    if (connected.value) {
      await disconnect()
    } else {
      await connect()
    }
  }

  onUnmounted(() => {
    disconnect()
  })

  return {
    connected: readonly(connected),
    connecting: readonly(connecting),
    status: readonly(status),
    connect,
    disconnect,
    toggle,
  }
}
