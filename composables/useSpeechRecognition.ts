import { ref } from 'vue'

export function useSpeechRecognition() {
  const isListening = ref(false)
  const isSupported = ref(
    typeof window !== 'undefined' && 'webkitSpeechRecognition' in window
  )

  let recognition: any = null

  function start(onResult: (transcript: string) => void) {
    if (!isSupported.value) {
      console.warn('[SpeechRecognition] Not supported in this browser')
      return
    }

    if (isListening.value) {
      stop()
      return
    }

    // @ts-expect-error webkitSpeechRecognition is not in types
    recognition = new webkitSpeechRecognition()
    recognition.continuous = false
    recognition.interimResults = false
    recognition.lang = 'en-US'

    recognition.onstart = () => {
      isListening.value = true
      console.log('[SpeechRecognition] Started listening')
    }

    recognition.onresult = (event: any) => {
      const transcript = event.results[0][0].transcript
      console.log('[SpeechRecognition] Result:', transcript)
      onResult(transcript)
    }

    recognition.onerror = (event: any) => {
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
