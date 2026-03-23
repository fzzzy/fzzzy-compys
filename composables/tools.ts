/**
 * Shared Tools abstraction for LLM tool calling.
 *
 * Mirrors agent_daedalus's Python BaseTools but in TypeScript.
 * Used by both agent_daedalus (RestTools) and s2smde (McpTools + ClientTools).
 */

export interface ToolParameter {
  type: string;
  description?: string;
  properties?: Record<string, ToolParameter>;
  required?: string[];
}

export interface ToolDefinition {
  name: string;
  description: string;
  parameters: ToolParameter;
}

export interface Tools {
  getTools(): Promise<ToolDefinition[]>;
  invokeTool(name: string, params: Record<string, unknown>): Promise<string>;
  connect?(): Promise<void>;
  disconnect?(): Promise<void>;
}

/** Abstracts ephemeral token acquisition for Gemini Live sessions. */
export interface LiveSession {
  getEphemeralToken(): Promise<string>;
}

/** Tools backed by REST endpoints (GET /api/tools, POST /api/tools/{name}). */
export class RestTools implements Tools {
  private baseUrl: string;

  constructor(baseUrl = "/api") {
    this.baseUrl = baseUrl;
  }

  async getTools(): Promise<ToolDefinition[]> {
    const resp = await fetch(`${this.baseUrl}/tools`);
    const data = await resp.json();
    return data.tools || [];
  }

  async invokeTool(
    name: string,
    params: Record<string, unknown>,
  ): Promise<string> {
    const resp = await fetch(
      `${this.baseUrl}/tools/${encodeURIComponent(name)}`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ parameters: params }),
      },
    );
    const data = await resp.json();
    const result = data.result ?? data.error ?? "No result";
    return typeof result === "string" ? result : JSON.stringify(result);
  }
}

/** LiveSession backed by POST /api/gemini-session. */
export class RestLiveSession implements LiveSession {
  private baseUrl: string;

  constructor(baseUrl = "/api") {
    this.baseUrl = baseUrl;
  }

  async getEphemeralToken(): Promise<string> {
    const resp = await fetch(`${this.baseUrl}/gemini-session`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({}),
    });
    if (!resp.ok)
      throw new Error(`Failed to get Gemini session: ${resp.status}`);
    const data = await resp.json();
    return data.token;
  }
}

/** Registry for client-side tools (not backed by a server). */
export class ClientTools implements Tools {
  private entries: Array<{
    definition: ToolDefinition;
    execute: (params: Record<string, unknown>) => Promise<string>;
  }> = [];

  register(
    definition: ToolDefinition,
    execute: (params: Record<string, unknown>) => Promise<string>,
  ): void {
    this.entries.push({ definition, execute });
  }

  async getTools(): Promise<ToolDefinition[]> {
    return this.entries.map((e) => e.definition);
  }

  async invokeTool(
    name: string,
    params: Record<string, unknown>,
  ): Promise<string> {
    const entry = this.entries.find((e) => e.definition.name === name);
    if (!entry) throw new Error(`Unknown client tool: ${name}`);
    return entry.execute(params);
  }
}

/** Merges multiple Tools instances (like Python's MultiTool). */
export class CompositeTools implements Tools {
  private delegates: Tools[];
  private toolMap: Map<string, Tools> | null = null;

  constructor(...delegates: Tools[]) {
    this.delegates = delegates;
  }

  async connect(): Promise<void> {
    for (const d of this.delegates) await d.connect?.();
    this.toolMap = null;
  }

  async disconnect(): Promise<void> {
    for (const d of this.delegates) await d.disconnect?.();
    this.toolMap = null;
  }

  private async buildMap(): Promise<Map<string, Tools>> {
    if (this.toolMap) return this.toolMap;
    const map = new Map<string, Tools>();
    for (const d of this.delegates) {
      const tools = await d.getTools();
      for (const t of tools) map.set(t.name, d);
    }
    this.toolMap = map;
    return map;
  }

  async getTools(): Promise<ToolDefinition[]> {
    const all: ToolDefinition[] = [];
    for (const d of this.delegates) all.push(...(await d.getTools()));
    return all;
  }

  async invokeTool(
    name: string,
    params: Record<string, unknown>,
  ): Promise<string> {
    const map = await this.buildMap();
    const delegate = map.get(name);
    if (!delegate) throw new Error(`Tool not found: ${name}`);
    return delegate.invokeTool(name, params);
  }
}
