import { ref } from 'vue'

export function useSpeechSynthesis() {
  const muted = ref(true)
  const unspoken = ref('')

  function speak(text: string) {
    unspoken.value += text
    const firstMatch = unspoken.value.search(/[.?!]/g)
    if (firstMatch !== -1) {
      const toSpeak = unspoken.value.slice(0, firstMatch + 1)
      unspoken.value = unspoken.value.slice(firstMatch + 1)
      if (!muted.value) {
        const utterance = new SpeechSynthesisUtterance()
        utterance.text = toSpeak
        window.speechSynthesis.speak(utterance)
      }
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
