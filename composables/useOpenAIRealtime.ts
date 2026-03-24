/**
 * OpenAI Realtime adapter utilities.
 *
 * Converts the shared Tools interface into OpenAI Realtime SDK tool[] format.
 * Handles JSON Schema → Zod conversion needed by @openai/agents-realtime.
 */

import { tool } from '@openai/agents-realtime'
import { z } from 'zod'
import type { Tools, ToolParameter } from './tools'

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
    ;(t as any).execute = execute
    return t
  })
}
