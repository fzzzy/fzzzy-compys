<script setup lang="ts">
import { ref, watch, onUnmounted } from 'vue'

const props = defineProps<{
  level: number
  active: boolean
  width?: number
  height?: number
}>()

const canvas = ref<HTMLCanvasElement | null>(null)
let smoothLevel = 0
let animFrame = 0

function draw() {
  const el = canvas.value
  if (!el) {
    if (props.active) animFrame = requestAnimationFrame(draw)
    return
  }
  const ctx = el.getContext('2d')!
  const w = el.width
  const h = el.height

  ctx.clearRect(0, 0, w, h)
  ctx.fillStyle = '#111'
  ctx.fillRect(0, 0, w, h)

  // Smooth the level toward the current peak
  smoothLevel = Math.max(props.level, smoothLevel * 0.9)

  const totalBars = 30
  const barW = Math.floor(w / totalBars)
  const gap = 2
  const activeBars = Math.round(smoothLevel * totalBars)

  for (let i = 0; i < totalBars; i++) {
    const x = i * barW
    if (i < activeBars) {
      const ratio = i / totalBars
      if (ratio < 0.5) ctx.fillStyle = '#4caf50'
      else if (ratio < 0.75) ctx.fillStyle = '#ffeb3b'
      else ctx.fillStyle = '#f44336'
    } else {
      ctx.fillStyle = '#333'
    }
    ctx.fillRect(x, 1, barW - gap, h - 2)
  }

  if (props.active) {
    animFrame = requestAnimationFrame(draw)
  } else {
    ctx.clearRect(0, 0, w, h)
  }
}

function stop() {
  cancelAnimationFrame(animFrame)
  const el = canvas.value
  if (el) {
    const ctx = el.getContext('2d')!
    ctx.clearRect(0, 0, el.width, el.height)
  }
  smoothLevel = 0
}

watch(
  () => props.active,
  (isActive) => {
    if (isActive) {
      animFrame = requestAnimationFrame(draw)
    } else {
      stop()
    }
  }
)

onUnmounted(() => stop())
</script>

<template>
  <canvas
    ref="canvas"
    class="vu-meter"
    :width="width ?? 200"
    :height="height ?? 20"
  />
</template>

<style scoped>
.vu-meter {
  display: block;
  background: #111;
  border-radius: 3px;
}
</style>
