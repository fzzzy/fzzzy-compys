/**
 * MCP-backed Tools implementation.
 *
 * Wraps the MCP client to conform to the shared Tools interface.
 * Optionally strips specified parameters from tool schemas (e.g. 'page')
 * that are injected automatically at invocation time.
 */

import { Client } from '@modelcontextprotocol/sdk/client/index.js'
import { StreamableHTTPClientTransport } from '@modelcontextprotocol/sdk/client/streamableHttp.js'
import type { Tools, ToolDefinition, ToolParameter } from './tools'

/** Shape of individual content items returned by MCP callTool. */
interface McpContentItem {
  type: string
  text?: string
}

function extractMcpText(content: McpContentItem[] | unknown): string {
  if (!Array.isArray(content)) return ''
  return (content as McpContentItem[])
    .filter((c: McpContentItem) => c.type === 'text')
    .map((c: McpContentItem) => c.text ?? '')
    .join('\n')
}

export class McpTools implements Tools {
  private client: Client | null = null
  private mcpUrl: string
  private clientName: string
  private injectedParams: Record<string, () => unknown>

  /**
   * @param mcpUrl - URL of the MCP endpoint (e.g. '/mcp/')
   * @param options.clientName - MCP client name for the handshake
   * @param options.injectedParams - Parameters to strip from schemas and inject at invocation time.
   *   Keys are parameter names, values are functions returning the value to inject.
   *   Example: { page: () => currentPage } strips 'page' from tool schemas and adds it to every call.
   */
  constructor(
    mcpUrl: string = '/mcp/',
    options: {
      clientName?: string
      injectedParams?: Record<string, () => unknown>
    } = {}
  ) {
    this.mcpUrl = mcpUrl
    this.clientName = options.clientName ?? 'mcp-tools'
    this.injectedParams = options.injectedParams ?? {}
  }

  async connect(): Promise<void> {
    this.client = new Client({
      name: this.clientName,
      version: '1.0.0',
    })
    const transport = new StreamableHTTPClientTransport(
      new URL(this.mcpUrl, window.location.origin)
    )
    await this.client.connect(transport)
  }

  async disconnect(): Promise<void> {
    if (this.client) {
      await this.client.close()
      this.client = null
    }
  }

  async getTools(): Promise<ToolDefinition[]> {
    if (!this.client) throw new Error('McpTools not connected')
    const { tools } = await this.client.listTools()
    const stripKeys = new Set(Object.keys(this.injectedParams))

    return tools.map(
      (t: { name: string; description?: string; inputSchema: unknown }) => {
        const rawSchema = t.inputSchema as {
          type: string
          properties?: Record<string, ToolParameter>
          required?: string[]
        } | null
        const filtered: ToolParameter = {
          type: rawSchema?.type ?? 'object',
          properties: rawSchema?.properties
            ? Object.fromEntries(
                Object.entries(rawSchema.properties).filter(
                  ([key]) => !stripKeys.has(key)
                )
              )
            : {},
          required: rawSchema?.required?.filter((r) => !stripKeys.has(r)),
        }
        return {
          name: t.name,
          description: t.description ?? t.name,
          parameters: filtered,
        }
      }
    )
  }

  async invokeTool(
    name: string,
    params: Record<string, unknown>
  ): Promise<string> {
    if (!this.client) throw new Error('McpTools not connected')
    const injected: Record<string, unknown> = {}
    for (const [key, getter] of Object.entries(this.injectedParams)) {
      injected[key] = getter()
    }
    const result = await this.client.callTool({
      name,
      arguments: { ...params, ...injected },
    })
    return extractMcpText(result.content)
  }

  /** Expose the raw MCP client for cases that need it. */
  getClient(): Client | null {
    return this.client
  }
}
