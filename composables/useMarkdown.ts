import { Marked, type Token, type TokensList } from 'marked'
import { markedHighlight } from 'marked-highlight'
import hljs from 'highlight.js/lib/common'
import DOMPurify from 'dompurify'
import 'highlight.js/styles/github.css'

// Markdown as a model writes it: GitHub's flavour, tables included, with
// code coloured by highlight.js where the fence names a language it knows.
const markdown = new Marked(
  markedHighlight({
    emptyLangClass: 'hljs',
    langPrefix: 'hljs language-',
    highlight(code, lang) {
      const language = hljs.getLanguage(lang) ? lang : 'plaintext'
      return hljs.highlight(code, { language }).value
    },
  })
)

// What a model writes is not trusted: marked passes HTML through as it is,
// and v-html would run it. A purifier of our own, so its hook is ours too:
// a link opens beside the chat, not in its place.
const purify = DOMPurify(window)
purify.addHook('afterSanitizeAttributes', (node) => {
  if (node.tagName === 'A' && node.hasAttribute('href')) {
    node.setAttribute('target', '_blank')
    node.setAttribute('rel', 'noopener noreferrer')
  }
})

function render(tokens: Token[], links: TokensList['links']): string {
  const list = Object.assign(tokens, { links }) as TokensList
  // What parse() does between lexing and rendering: the extensions' own
  // pass over the tokens, which is where highlighting colours the code
  const walk = markdown.defaults.walkTokens
  if (walk) markdown.walkTokens(list, walk)
  return purify.sanitize(markdown.parser(list))
}

// A piece of rendered Markdown, keyed to stay put while what follows grows
export interface MarkdownBlock {
  key: string
  html: string
}

/**
 * Markdown that streams in, as blocks: those finished, rendered once and
 * kept, and the last, rendered again as it grows. Call what this returns
 * with the text so far, each time it grows; wrap it in the app's computed.
 * (No Vue here: an app's Vue and this package's own are two copies.)
 *
 * A block is finished once another has begun after it -- the lexer's every
 * token but the last that is not blank space. Re-rendering the whole text
 * with every chunk replaced the whole of it in the page, and with it any
 * selection; as blocks, only the last changes.
 */
export function createMarkdownStream(): (source: string) => MarkdownBlock[] {
  let finished: MarkdownBlock[] = []
  // The text the finished blocks were made of
  let finishedText = ''

  return (source) => {
    const text = source.replace(/\r\n?/g, '\n')
    // Not the same text going on -- another message: start again
    if (!text.startsWith(finishedText)) {
      finished = []
      finishedText = ''
    }
    const rest = text.slice(finishedText.length)
    const tokens = markdown.lexer(rest)

    // The tokens remake the text exactly, or none are taken as finished
    let growing = tokens.length
    if (tokens.map((token) => token.raw).join('') === rest) {
      while (growing > 0 && tokens[growing - 1]!.type === 'space') growing--
      growing = Math.max(growing - 1, 0)
    } else {
      growing = 0
    }

    for (const token of tokens.slice(0, growing)) {
      if (token.type !== 'space') {
        finished.push({
          key: `block-${finished.length}`,
          html: render([token], tokens.links),
        })
      }
      finishedText += token.raw
    }

    const last = tokens.slice(growing).filter((token) => token.type !== 'space')
    if (!last.length) return [...finished]
    return [
      ...finished,
      { key: `block-${finished.length}`, html: render(last, tokens.links) },
    ]
  }
}

export function useMarkdown() {
  // A whole text, rendered at once
  function parse(content: string): string {
    return purify.sanitize(markdown.parse(content, { async: false }))
  }

  return { parse }
}
