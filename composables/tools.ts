/**
 * Shared Tools abstraction for LLM tool calling.
 *
 * Defines interfaces that projects implement to provide tools and
 * ephemeral tokens. Includes generic implementations (ClientTools,
 * CompositeTools) that don't depend on any specific backend.
 */

export interface ToolParameter {
  type: string
  description?: string
  properties?: Record<string, ToolParameter>
  required?: string[]
}

export interface ToolDefinition {
  name: string
  description: string
  parameters: ToolParameter
}

export interface Tools {
  getTools(): Promise<ToolDefinition[]>
  invokeTool(name: string, params: Record<string, unknown>): Promise<string>
  connect?(): Promise<void>
  disconnect?(): Promise<void>
}

/** Abstracts ephemeral token acquisition for realtime sessions. */
export interface LiveSession {
  getEphemeralToken(): Promise<string>
}

/** Registry for client-side tools (not backed by a server). */
export class ClientTools implements Tools {
  private entries: Array<{
    definition: ToolDefinition
    execute: (params: Record<string, unknown>) => Promise<string>
  }> = []

  register(
    definition: ToolDefinition,
    execute: (params: Record<string, unknown>) => Promise<string>
  ): void {
    this.entries.push({ definition, execute })
  }

  async getTools(): Promise<ToolDefinition[]> {
    return this.entries.map((e) => e.definition)
  }

  async invokeTool(
    name: string,
    params: Record<string, unknown>
  ): Promise<string> {
    const entry = this.entries.find((e) => e.definition.name === name)
    if (!entry) throw new Error(`Unknown client tool: ${name}`)
    return entry.execute(params)
  }
}

/** Merges multiple Tools instances (like Python's MultiTool). */
export class CompositeTools implements Tools {
  private delegates: Tools[]
  private toolMap: Map<string, Tools> | null = null

  constructor(...delegates: Tools[]) {
    this.delegates = delegates
  }

  async connect(): Promise<void> {
    for (const d of this.delegates) await d.connect?.()
    this.toolMap = null
  }

  async disconnect(): Promise<void> {
    for (const d of this.delegates) await d.disconnect?.()
    this.toolMap = null
  }

  private async buildMap(): Promise<Map<string, Tools>> {
    if (this.toolMap) return this.toolMap
    const map = new Map<string, Tools>()
    for (const d of this.delegates) {
      const tools = await d.getTools()
      for (const t of tools) map.set(t.name, d)
    }
    this.toolMap = map
    return map
  }

  async getTools(): Promise<ToolDefinition[]> {
    const all: ToolDefinition[] = []
    for (const d of this.delegates) all.push(...(await d.getTools()))
    return all
  }

  async invokeTool(
    name: string,
    params: Record<string, unknown>
  ): Promise<string> {
    const map = await this.buildMap()
    const delegate = map.get(name)
    if (!delegate) throw new Error(`Tool not found: ${name}`)
    return delegate.invokeTool(name, params)
  }
}
