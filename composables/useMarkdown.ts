import {
  Marked,
  type MarkedExtension,
  type Token,
  type Tokens,
  type TokensList,
} from 'marked'
import { markedHighlight } from 'marked-highlight'
import hljs from 'highlight.js/lib/common'
import katex, { type KatexOptions } from 'katex'
import DOMPurify from 'dompurify'
import 'highlight.js/styles/github.css'
import 'katex/dist/katex.min.css'

// Math that will not render shows as its source, in red, rather than
// failing the reply; and it comes with MathML, which a screen reader reads.
const KATEX: KatexOptions = { throwOnError: false, output: 'htmlAndMathml' }

interface MathToken extends Tokens.Generic {
  text: string
  displayMode: boolean
}

function renderMath(token: Tokens.Generic): string {
  const math = token as MathToken
  return katex.renderToString(math.text, {
    ...KATEX,
    displayMode: math.displayMode,
  })
}

// Dollars, as Markdown with math has them -- the rules marked-katex-
// extension had: $x$ inline and $$x$$ displayed, opening at the start or
// after a space, and closing before a space, punctuation or the end, so a
// price -- $5 and $10 -- is left alone; and $ or $$ on lines of their own
// around a block. One or two, the same either side, and none empty
const DOLLARS_INLINE =
  /^(\${1,2})(?!\$)((?:\\.|[^\\\n])*?(?:\\.|[^\\\n$]))\1(?=[\s?!.,:？！。，：]|$)/
const DOLLARS_BLOCK = /^(\${1,2})\n((?:\\[^]|[^\\])+?)\n\1(?:\n|$)/

// Where a $ that may open inline math is, if one is: one at the start, or
// after a space, that its rule takes
function dollarsStart(src: string): number | undefined {
  let at = 0
  while (at < src.length) {
    const index = src.indexOf('$', at)
    if (index < 0) return undefined
    if (
      (index === 0 || src[index - 1] === ' ') &&
      DOLLARS_INLINE.test(src.slice(index))
    ) {
      return index
    }
    // Past this $ and any that follow it at once
    at = index + 1
    while (src[at] === '$') at++
  }
  return undefined
}

// Math's delimiters, both kinds models write: dollars, as above, and
// LaTeX's own, \(...\) inline and \[...\] displayed. A \[ that opens a
// line is a block of its own; one in a sentence is displayed where it
// stands.
const mathDelimiters: MarkedExtension = {
  extensions: [
    {
      name: 'dollarsBlock',
      level: 'block',
      tokenizer(src) {
        const match = DOLLARS_BLOCK.exec(src)
        if (!match) return undefined
        return {
          type: 'dollarsBlock',
          raw: match[0],
          text: match[2]!.trim(),
          displayMode: match[1]!.length === 2,
        }
      },
      renderer: (token) => renderMath(token) + '\n',
    },
    {
      name: 'dollarsInline',
      level: 'inline',
      start: dollarsStart,
      tokenizer(src) {
        const match = DOLLARS_INLINE.exec(src)
        if (!match) return undefined
        return {
          type: 'dollarsInline',
          raw: match[0],
          text: match[2]!.trim(),
          displayMode: match[1]!.length === 2,
        }
      },
      renderer: renderMath,
    },
    {
      name: 'latexBlock',
      level: 'block',
      tokenizer(src) {
        const match = /^\\\[([^]+?)\\\][ \t]*(?:\n|$)/.exec(src)
        if (!match) return undefined
        return {
          type: 'latexBlock',
          raw: match[0],
          text: match[1]!.trim(),
          displayMode: true,
        }
      },
      renderer: (token) => renderMath(token) + '\n',
    },
    {
      name: 'latexInline',
      level: 'inline',
      start(src) {
        const index = src.search(/\\[([]/)
        return index < 0 ? undefined : index
      },
      tokenizer(src) {
        const match = /^\\\(([^]+?)\\\)|^\\\[([^]+?)\\\]/.exec(src)
        if (!match) return undefined
        return {
          type: 'latexInline',
          raw: match[0],
          text: (match[1] ?? match[2])!.trim(),
          displayMode: match[2] !== undefined,
        }
      },
      renderer: renderMath,
    },
  ],
}

// Markdown as a model writes it: GitHub's flavour, tables included, with
// code coloured by highlight.js where the fence names a language it knows,
// and math typeset by KaTeX. Dollars only as Markdown with math has them:
// $x$ set off by spaces or punctuation, so prices are left alone.
const markdown = new Marked(
  markedHighlight({
    emptyLangClass: 'hljs',
    langPrefix: 'hljs language-',
    highlight(code, lang) {
      const language = hljs.getLanguage(lang) ? lang : 'plaintext'
      return hljs.highlight(code, { language }).value
    },
  }),
  mathDelimiters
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
