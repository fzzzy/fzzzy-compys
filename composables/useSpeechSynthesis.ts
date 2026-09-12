import { ref } from 'vue'

export function useSpeechSynthesis() {
  const muted = ref(true)
  const unspoken = ref('')

  /**
   * Buffer until there is a whole sentence, then say it.
   *
   * Every whole sentence, not the first one: a caller that arrives a token
   * at a time rarely has more than one waiting, but a caller that arrives a
   * line at a time often does, and saying one per call leaves it a paragraph
   * behind and never says the last sentence at all.
   *
   * Muted still consumes: what went by while the voice was off is not said
   * later, it is missed.
   */
  function speak(text: string) {
    unspoken.value += text
    let end = unspoken.value.search(/[.?!]/)
    while (end !== -1) {
      const toSpeak = unspoken.value.slice(0, end + 1)
      unspoken.value = unspoken.value.slice(end + 1)
      if (!muted.value) {
        const utterance = new SpeechSynthesisUtterance()
        utterance.text = toSpeak
        window.speechSynthesis.speak(utterance)
      }
      end = unspoken.value.search(/[.?!]/)
    }
  }

  function toggleMute() {
    muted.value = !muted.value
  }

  function clearBuffer() {
    unspoken.value = ''
  }

  return {
    muted,
    speak,
    toggleMute,
    clearBuffer,
  }
}
