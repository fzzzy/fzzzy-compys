<script setup lang="ts">
defineProps<{
  status: 'idle' | 'connecting' | 'connected'
}>()

defineEmits<{
  click: []
}>()
</script>

<template>
  <button
    class="mic-btn"
    :class="status"
    :disabled="status === 'connecting'"
    @click="$emit('click')"
  >
    <template v-if="status === 'connecting'">&#x23F3;</template>
    <template v-else-if="status === 'connected'">&#x1F6D1;</template>
    <template v-else>&#x1F534;</template>
  </button>
</template>

<style scoped>
.mic-btn {
  width: 60px;
  height: 60px;
  border-radius: 50%;
  border: 2px solid #ddd;
  background: #fff;
  cursor: pointer;
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 1.5rem;
  transition: all 0.2s;
  box-shadow: 0 2px 8px rgba(0, 0, 0, 0.15);
  z-index: 1000;
}
.mic-btn:hover {
  background: #f5f5f5;
  transform: scale(1.05);
}
.mic-btn:active {
  transform: scale(0.95);
}
.mic-btn.connecting {
  border-color: #f0ad4e;
  background: #fff8e1;
  cursor: wait;
  animation: pulse 1s infinite;
}
.mic-btn.connected {
  border-color: #859900;
  background: #e8f5e9;
}
@keyframes pulse {
  0%,
  100% {
    opacity: 1;
  }
  50% {
    opacity: 0.5;
  }
}
</style>
