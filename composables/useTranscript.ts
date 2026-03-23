import { ref } from 'vue'

export function useTranscript() {
  const content = ref('')

  function append(text: string) {
    content.value += text
  }

  function clear() {
    content.value = ''
  }

  function download(filename: string = 'transcript.md') {
    const blob = new Blob([content.value], { type: 'text/markdown' })
    const url = URL.createObjectURL(blob)
    const a = document.createElement('a')
    a.href = url
    a.download = filename
    a.click()
    URL.revokeObjectURL(url)
  }

  return {
    content,
    append,
    clear,
    download,
  }
}
