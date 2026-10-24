/**
 * Gemini Live realtime audio transport.
 *
 * Provides both a low-level GeminiRealtimeSession class and a Vue composable
 * useGeminiRealtime() with reactive state and automatic cleanup.
 *
 * Audio pipeline:
 * - ScriptProcessorNode capture at 16kHz
 * - @google/genai SDK for WebSocket communication
 * - AudioBufferSourceNode for gapless playback at 24kHz
 *
 * Parameterized on Tools + LiveSession interfaces so it works in any project.
 */

import { ref, readonly, onUnmounted } from 'vue'
import {
  EndSensitivity,
  GoogleGenAI,
  Modality,
  StartSensitivity,
  type Tool,
  type Session,
  type LiveServerMessage,
} from '@google/genai'
import type { Tools, LiveSession } from './tools'

// A tool call is told of as it starts, and whatever onToolCall returns for it
// -- an element it drew, or an id of its own -- is handed back with its
// result or its error, to say which call that was
export interface RealtimeCallbacks<Handle = HTMLElement> {
  onTranscriptDelta: (text: string) => void
  onTranscriptDone: () => void
  onInputTranscript: (text: string) => void
  onStatus: (text: string) => void
  onLevel: (level: number) => void
  onToolCall?: (name: string, args: Record<string, unknown>) => Handle
  onToolResult?: (handle: Handle, result: string) => void
  onToolError?: (handle: Handle, error: string) => void
  onWavReady?: (blob: Blob, durationSecs: number) => void
}

export interface UseGeminiRealtimeOptions<Handle = HTMLElement> {
  tools: Tools
  liveSession: LiveSession
  callbacks: RealtimeCallbacks<Handle>
  systemInstruction: string
  voice?: string
}

/**
 * Vue composable for Gemini Live realtime audio sessions.
 *
 * Returns reactive state and connect/disconnect/toggle methods.
 * Automatically disconnects when the component unmounts.
 */
export function useGeminiRealtime<Handle = HTMLElement>(
  options: UseGeminiRealtimeOptions<Handle>
) {
  const connected = ref(false)
  const connecting = ref(false)
  const status = ref('')

  let session: GeminiRealtimeSession<Handle> | null = null

  const wrappedCallbacks: RealtimeCallbacks<Handle> = {
    ...options.callbacks,
    onStatus: (text: string) => {
      status.value = text
      options.callbacks.onStatus(text)
    },
  }

  async function connect() {
    if (connected.value || connecting.value) return
    connecting.value = true
    session = new GeminiRealtimeSession(
      wrappedCallbacks,
      options.tools,
      options.liveSession
    )
    try {
      await session.start(options.systemInstruction, options.voice)
      connecting.value = false
      connected.value = true
    } catch (e) {
      console.error('Gemini realtime error:', e)
      session = null
      connecting.value = false
    }
  }

  function disconnect() {
    session?.stop()
    session = null
    connected.value = false
    connecting.value = false
  }

  async function toggle() {
    if (connected.value) {
      disconnect()
    } else {
      await connect()
    }
  }

  onUnmounted(() => disconnect())

  return {
    connected: readonly(connected),
    connecting: readonly(connecting),
    status: readonly(status),
    connect,
    disconnect,
    toggle,
  }
}

// ============================================================================
// Constants
// ============================================================================
const TARGET_SAMPLE_RATE = 16000
const PLAYBACK_SAMPLE_RATE = 24000

// ============================================================================
// AudioStreamer — gapless playback using AudioBufferSourceNode
// Same approach as live-api-web-console src/lib/audio-streamer.ts
// ============================================================================
class AudioStreamer {
  private context: AudioContext
  private gainNode: GainNode
  private queue: Float32Array[] = []
  private isPlaying = false
  private nextStartTime = 0

  constructor(context: AudioContext) {
    this.context = context
    this.gainNode = context.createGain()
    this.gainNode.connect(context.destination)
  }

  addPCM16(chunk: Uint8Array): void {
    const dataView = new DataView(
      chunk.buffer,
      chunk.byteOffset,
      chunk.byteLength
    )
    const float32 = new Float32Array(chunk.length / 2)
    for (let i = 0; i < float32.length; i++) {
      const int16 = dataView.getInt16(i * 2, true)
      float32[i] = int16 / 32768
    }
    this.queue.push(float32)
    this.scheduleBuffers()
  }

  private scheduleBuffers(): void {
    if (this.context.state === 'suspended') {
      this.context.resume()
    }

    const currentTime = this.context.currentTime
    if (!this.isPlaying || this.nextStartTime < currentTime) {
      this.nextStartTime = currentTime + 0.05
      this.isPlaying = true
    }

    while (this.queue.length > 0) {
      const float32 = this.queue.shift()!
      const audioBuffer = this.context.createBuffer(
        1,
        float32.length,
        this.context.sampleRate
      )
      audioBuffer.getChannelData(0).set(float32)

      const source = this.context.createBufferSource()
      source.buffer = audioBuffer
      source.connect(this.gainNode)
      source.start(this.nextStartTime)

      this.nextStartTime += audioBuffer.duration
    }
  }

  stop(): void {
    this.queue = []
    this.isPlaying = false
  }
}

// ============================================================================
// Base64 helpers
// ============================================================================
function arrayBufferToBase64(buffer: ArrayBuffer): string {
  const bytes = new Uint8Array(buffer)
  let binary = ''
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i])
  }
  return window.btoa(binary)
}

function base64ToArrayBuffer(base64: string): ArrayBuffer {
  const binary = window.atob(base64)
  const bytes = new Uint8Array(binary.length)
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i)
  }
  return bytes.buffer
}

// ============================================================================
// Main session class
// ============================================================================
export class GeminiRealtimeSession<Handle = HTMLElement> {
  private session: Session | null = null
  private audioContext: AudioContext | null = null
  private playbackContext: AudioContext | null = null
  private scriptProcessor: ScriptProcessorNode | null = null
  private audioStreamer: AudioStreamer | null = null
  private mediaStream: MediaStream | null = null
  private callbacks: RealtimeCallbacks<Handle>
  private tools: Tools
  private liveSession: LiveSession
  private outputTranscriptBuffer = ''
  // What is said to it, as Gemini transcribes it in pieces, until its reply
  // begins: the speaker's turn is then over
  private inputTranscriptBuffer = ''
  private audioChunkCount = 0
  private recordedSamples: Int16Array[] = []

  constructor(
    callbacks: RealtimeCallbacks<Handle>,
    tools: Tools,
    liveSession: LiveSession
  ) {
    this.callbacks = callbacks
    this.tools = tools
    this.liveSession = liveSession
  }

  async start(
    systemInstruction: string,
    voice: string = 'Kore'
  ): Promise<void> {
    this.callbacks.onStatus('Connecting...')

    // 1. Get ephemeral token
    const token = await this.liveSession.getEphemeralToken()
    this.callbacks.onStatus('Got token, loading tools...')

    // 2. Fetch available tools
    const serverTools = await this.tools.getTools()
    const functionDeclarations = serverTools.map((t) => ({
      name: t.name,
      description: t.description || t.name,
      parameters: t.parameters || { type: 'object', properties: {} },
    }))
    console.log(
      '[Tools] loaded',
      functionDeclarations.length,
      'tools:',
      functionDeclarations.map((t) => t.name)
    )

    this.callbacks.onStatus('Connecting via SDK...')

    // 3. Connect using SDK
    const client = new GoogleGenAI({
      apiKey: token,
      httpOptions: { apiVersion: 'v1alpha' },
    })

    this.session = await client.live.connect({
      model: 'models/gemini-3.8-live',
      config: {
        responseModalities: [Modality.AUDIO],
        speechConfig: {
          voiceConfig: {
            prebuiltVoiceConfig: { voiceName: voice },
          },
        },
        systemInstruction: {
          parts: [{ text: systemInstruction }],
        },
        tools:
          functionDeclarations.length > 0
            ? ([{ functionDeclarations }] as Tool[])
            : undefined,
        inputAudioTranscription: {},
        outputAudioTranscription: {},
        realtimeInputConfig: {
          automaticActivityDetection: {
            disabled: false,
            startOfSpeechSensitivity: StartSensitivity.START_SENSITIVITY_HIGH,
            endOfSpeechSensitivity: EndSensitivity.END_SENSITIVITY_LOW,
            silenceDurationMs: 300,
          },
        },
      },
      callbacks: {
        onopen: () => {
          console.log('[Gemini SDK] connected')
          this.callbacks.onStatus('Connected, starting audio...')
        },
        onmessage: (msg: LiveServerMessage) => this.handleSDKMessage(msg),
        onerror: (e: ErrorEvent) => console.error('[Gemini SDK] error:', e),
        onclose: (e: CloseEvent) =>
          console.log('[Gemini SDK] closed:', e.code, e.reason),
      },
    })

    // 4. Set up audio
    await this.setupAudio()
    this.callbacks.onStatus('Listening...')
  }

  private async setupAudio(): Promise<void> {
    this.mediaStream = await navigator.mediaDevices.getUserMedia({
      audio: {
        channelCount: 1,
        echoCancellation: true,
        noiseSuppression: true,
        autoGainControl: true,
      },
    })

    // 16kHz AudioContext
    this.audioContext = new AudioContext({ sampleRate: TARGET_SAMPLE_RATE })
    console.log('[Audio] capture sampleRate:', this.audioContext.sampleRate)

    if (this.audioContext.state === 'suspended') {
      await this.audioContext.resume()
    }

    // ScriptProcessorNode — reliable in both Safari and Chrome
    const source = this.audioContext.createMediaStreamSource(this.mediaStream)
    const bufferSize = 4096
    this.scriptProcessor = this.audioContext.createScriptProcessor(
      bufferSize,
      1,
      1
    )

    let sendCount = 0

    this.scriptProcessor.onaudioprocess = (e) => {
      const inputData = e.inputBuffer.getChannelData(0)

      // Convert float32 to int16
      const int16 = new Int16Array(inputData.length)
      for (let i = 0; i < inputData.length; i++) {
        int16[i] = Math.max(-32768, Math.min(32767, inputData[i] * 32768))
      }

      // Save for WAV export
      this.recordedSamples.push(new Int16Array(int16))

      // VU meter
      let peak = 0
      for (let i = 0; i < inputData.length; i++) {
        const abs = Math.abs(inputData[i])
        if (abs > peak) peak = abs
      }
      this.callbacks.onLevel(peak)

      // Send via SDK
      if (this.session) {
        const base64 = arrayBufferToBase64(int16.buffer)
        if (sendCount === 0) {
          console.log(
            '[Send] first chunk: samples=',
            int16.length,
            'bytes:',
            int16.buffer.byteLength,
            'base64len:',
            base64.length,
            'first5int16:',
            Array.from(int16.slice(0, 5))
          )
        }
        this.session.sendRealtimeInput({
          audio: {
            data: base64,
            mimeType: 'audio/pcm;rate=16000',
          },
        })
        sendCount++
      }

      // Pass through silence (required for ScriptProcessorNode to keep firing)
      const outputData = e.outputBuffer.getChannelData(0)
      for (let i = 0; i < outputData.length; i++) {
        outputData[i] = 0
      }
    }

    source.connect(this.scriptProcessor)
    this.scriptProcessor.connect(this.audioContext.destination)
    console.log(
      '[Audio] ScriptProcessorNode connected, bufferSize:',
      bufferSize
    )

    // Playback at 24kHz
    this.playbackContext = new AudioContext({
      sampleRate: PLAYBACK_SAMPLE_RATE,
    })
    console.log('[Audio] playback sampleRate:', this.playbackContext.sampleRate)
    if (this.playbackContext.state === 'suspended') {
      await this.playbackContext.resume()
    }
    this.audioStreamer = new AudioStreamer(this.playbackContext)
  }

  private handleSDKMessage(msg: LiveServerMessage): void {
    const msgKeys = Object.entries(msg)
      .filter(([, value]) => value != null)
      .map(([key]) => key)
    if (msgKeys.length > 0 && !msgKeys.every((k) => k === 'serverContent')) {
      console.log(
        '[MSG keys]',
        msgKeys,
        JSON.stringify(msg, null, 2).slice(0, 500)
      )
    }
    const parts = msg.serverContent?.modelTurn?.parts
    if (parts) {
      for (const part of parts) {
        if (part.inlineData?.data) {
          this.audioChunkCount++
          const rawData: unknown = part.inlineData.data
          let pcmBytes: ArrayBuffer
          if (typeof rawData === 'string') {
            pcmBytes = base64ToArrayBuffer(rawData)
          } else if (rawData instanceof ArrayBuffer) {
            pcmBytes = rawData
          } else {
            continue
          }
          if (this.audioChunkCount <= 3) {
            const view = new Int16Array(pcmBytes)
            console.log(
              `[Recv audio #${this.audioChunkCount}]`,
              'bytes:',
              pcmBytes.byteLength,
              'samples:',
              view.length
            )
          }
          this.audioStreamer?.addPCM16(new Uint8Array(pcmBytes))
        }
      }
    }

    const inputTranscription = msg.serverContent?.inputTranscription?.text
    if (inputTranscription) this.inputTranscriptBuffer += inputTranscription
    if (
      msg.serverContent?.modelTurn ||
      msg.serverContent?.outputTranscription ||
      msg.serverContent?.turnComplete ||
      msg.toolCall
    ) {
      this.flushInputTranscript()
    }

    const outputTranscription = msg.serverContent?.outputTranscription?.text
    if (outputTranscription) {
      this.outputTranscriptBuffer += outputTranscription
      this.callbacks.onTranscriptDelta(outputTranscription)
    }

    if (msg.serverContent?.turnComplete) {
      console.log('[turnComplete] audioChunks:', this.audioChunkCount)
      if (this.outputTranscriptBuffer) {
        this.callbacks.onTranscriptDone()
        this.outputTranscriptBuffer = ''
      }
    }

    if (msg.serverContent?.interrupted) {
      this.outputTranscriptBuffer = ''
    }

    // Handle tool calls
    const toolCall = msg.toolCall
    if (toolCall?.functionCalls) {
      // Every field of the SDK's FunctionCall is optional, and this code has
      // always assumed all three are there -- which for a call the model
      // actually made they are. Asserted rather than defaulted so that a
      // missing one fails the same way it always has, instead of quietly
      // becoming an empty name.
      this.handleToolCalls(
        toolCall.functionCalls as Array<{
          id: string
          name: string
          args: Record<string, unknown>
        }>
      )
    }
  }

  private flushInputTranscript(): void {
    const said = this.inputTranscriptBuffer.trim()
    this.inputTranscriptBuffer = ''
    if (said) this.callbacks.onInputTranscript(said)
  }

  private async handleToolCalls(
    functionCalls: Array<{
      id: string
      name: string
      args: Record<string, unknown>
    }>
  ): Promise<void> {
    const responses = []

    for (const call of functionCalls) {
      console.log('[Tool call]', call.name, call.args)
      const handle = this.callbacks.onToolCall?.(call.name, call.args)

      try {
        const resultStr = await this.tools.invokeTool(call.name, call.args)
        console.log('[Tool result]', call.name, ':', resultStr.slice(0, 100))
        if (handle !== undefined)
          this.callbacks.onToolResult?.(handle, resultStr)

        let response: Record<string, unknown>
        try {
          response = JSON.parse(resultStr)
        } catch {
          response = { result: resultStr }
        }

        responses.push({
          id: call.id,
          name: call.name,
          response,
        })
      } catch (e) {
        console.error('[Tool error]', call.name, e)
        if (handle !== undefined)
          this.callbacks.onToolError?.(handle, String(e))
        responses.push({
          id: call.id,
          name: call.name,
          response: { error: String(e) },
        })
      }
    }

    // Send all tool responses back to the model
    if (this.session && responses.length > 0) {
      this.session.sendToolResponse({ functionResponses: responses })
      this.callbacks.onStatus('Listening...')
    }
  }

  stop(): void {
    if (this.recordedSamples.length > 0) {
      const totalSamples = this.recordedSamples.reduce(
        (sum, buf) => sum + buf.length,
        0
      )
      const sampleRate = this.audioContext?.sampleRate || TARGET_SAMPLE_RATE
      console.log(
        '[WAV] exporting',
        totalSamples,
        'samples at',
        sampleRate,
        'Hz'
      )

      const wavBlob = createWavBlobFromInt16(this.recordedSamples, sampleRate)
      const durationSecs = totalSamples / sampleRate

      if (this.callbacks.onWavReady) {
        this.callbacks.onWavReady(wavBlob, durationSecs)
      }

      this.callbacks.onStatus(
        'Stopped. WAV ready (' + durationSecs.toFixed(1) + 's)'
      )
      this.recordedSamples = []
    } else {
      this.callbacks.onStatus('Stopped.')
    }

    this.session?.close()
    this.session = null

    this.mediaStream?.getTracks().forEach((t) => t.stop())
    this.mediaStream = null

    this.scriptProcessor?.disconnect()
    this.scriptProcessor = null

    this.audioStreamer?.stop()
    this.audioStreamer = null

    this.audioContext?.close()
    this.audioContext = null

    this.playbackContext?.close()
    this.playbackContext = null
  }
}

function createWavBlobFromInt16(
  chunks: Int16Array[],
  sampleRate: number
): Blob {
  let totalLength = 0
  for (const chunk of chunks) totalLength += chunk.length

  const merged = new Int16Array(totalLength)
  let offset = 0
  for (const chunk of chunks) {
    merged.set(chunk, offset)
    offset += chunk.length
  }

  const dataSize = merged.length * 2
  const buffer = new ArrayBuffer(44 + dataSize)
  const view = new DataView(buffer)

  writeString(view, 0, 'RIFF')
  view.setUint32(4, 36 + dataSize, true)
  writeString(view, 8, 'WAVE')
  writeString(view, 12, 'fmt ')
  view.setUint32(16, 16, true)
  view.setUint16(20, 1, true)
  view.setUint16(22, 1, true)
  view.setUint32(24, sampleRate, true)
  view.setUint32(28, sampleRate * 2, true)
  view.setUint16(32, 2, true)
  view.setUint16(34, 16, true)
  writeString(view, 36, 'data')
  view.setUint32(40, dataSize, true)

  new Uint8Array(buffer).set(new Uint8Array(merged.buffer), 44)

  return new Blob([buffer], { type: 'audio/wav' })
}

function writeString(view: DataView, offset: number, str: string): void {
  for (let i = 0; i < str.length; i++) {
    view.setUint8(offset + i, str.charCodeAt(i))
  }
}
