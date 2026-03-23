import { marked } from 'marked'

export function useMarkdown() {
  function parse(content: string): string {
    return marked.parse(content, { async: false }) as string
  }

  return { parse }
}
