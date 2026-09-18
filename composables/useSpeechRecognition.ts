import { ref } from 'vue'

/**
 * The vendor-prefixed Web Speech API, named by hand.
 *
 * `webkitSpeechRecognition` is a prefix that never became a standard name, so
 * depending on whichever shape the installed lib.dom happens to have for it
 * is depending on the TypeScript version. What is written out below is only
 * what this file touches.
 *
 * Named so as not to collide with the global `SpeechRecognition` that newer
 * lib.dom versions do declare: two things with one name, one of them a
 * partial copy, is worse than either on its own.
 */
interface Heard {
  readonly results: ArrayLike<ArrayLike<{ readonly transcript: string }>>
}

interface Failed {
  readonly error: string
}

interface Recogniser {
  continuous: boolean
  interimResults: boolean
  lang: string
  onstart: (() => void) | null
  onresult: ((event: Heard) => void) | null
  onerror: ((event: Failed) => void) | null
  onend: (() => void) | null
  start(): void
  stop(): void
}

export function useSpeechRecognition() {
  const isListening = ref(false)
  const isSupported = ref(
    typeof window !== 'undefined' && 'webkitSpeechRecognition' in window
  )

  let recognition: Recogniser | null = null

  function start(onResult: (transcript: string) => void) {
    if (!isSupported.value) {
      console.warn('[SpeechRecognition] Not supported in this browser')
      return
    }

    if (isListening.value) {
      stop()
      return
    }

    // Reached through the window rather than as a bare global: it is the
    // same object either way, and this is the spelling that can be given a
    // type without a directive telling the compiler to look away.
    const made = (
      window as unknown as { webkitSpeechRecognition: new () => Recogniser }
    ).webkitSpeechRecognition
    recognition = new made()
    recognition.continuous = false
    recognition.interimResults = false
    recognition.lang = 'en-US'

    recognition.onstart = () => {
      isListening.value = true
      console.log('[SpeechRecognition] Started listening')
    }

    recognition.onresult = (event: Heard) => {
      const transcript = event.results[0][0].transcript
      console.log('[SpeechRecognition] Result:', transcript)
      onResult(transcript)
    }

    recognition.onerror = (event: Failed) => {
      console.error('[SpeechRecognition] Error:', event.error)
      isListening.value = false
    }

    recognition.onend = () => {
      isListening.value = false
      console.log('[SpeechRecognition] Stopped listening')
    }

    recognition.start()
  }

  function stop() {
    if (recognition) {
      recognition.stop()
      recognition = null
    }
    isListening.value = false
  }

  return {
    isListening,
    isSupported,
    start,
    stop,
  }
}
