/**
 * Shared LiveSession implementations for realtime providers.
 *
 * Standard backend shape:
 *   POST {url}  →  { "token": string }
 *
 * Default URLs:
 *   OpenAI:  /api/openai-token
 *   Gemini:  /api/gemini-token
 *
 * Both URL and request body are constructor options so projects can
 * customize per-request payloads (e.g., BYO-key flows) without
 * reimplementing the fetch wrapper.
 */

import type { LiveSession } from './tools'

export interface LiveSessionOptions {
  url?: string
  body?: () => unknown
}

async function fetchToken(url: string, body: () => unknown): Promise<string> {
  const payload = body()
  const init: RequestInit = { method: 'POST' }
  if (payload !== undefined) {
    init.headers = { 'Content-Type': 'application/json' }
    init.body = JSON.stringify(payload)
  }
  const resp = await fetch(url, init)
  if (!resp.ok) {
    const text = await resp.text().catch(() => '')
    throw new Error(`Token request failed: ${resp.status} ${text}`)
  }
  const data: { token?: string } = await resp.json()
  if (!data.token) throw new Error('No token in response')
  return data.token
}

export class OpenAILiveSession implements LiveSession {
  private url: string
  private body: () => unknown
  constructor(opts: LiveSessionOptions = {}) {
    this.url = opts.url ?? '/api/openai-token'
    this.body = opts.body ?? (() => undefined)
  }
  async getEphemeralToken(): Promise<string> {
    return fetchToken(this.url, this.body)
  }
}

export class GeminiLiveSession implements LiveSession {
  private url: string
  private body: () => unknown
  constructor(opts: LiveSessionOptions = {}) {
    this.url = opts.url ?? '/api/gemini-token'
    this.body = opts.body ?? (() => undefined)
  }
  async getEphemeralToken(): Promise<string> {
    return fetchToken(this.url, this.body)
  }
}
