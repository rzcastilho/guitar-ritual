// The AudioWorklet processor of the tuner, kept as source text so it ships inside app.js and is
// loaded from a Blob URL (research R-02). Plain JavaScript: it runs in the worklet scope.

export const WORKLET_NAME = "fm-tuner-tap"

/** 128-sample render quanta are collected into 512-sample hops and posted with their buffer transferred. */
export const WORKLET_SOURCE = `
class FmTunerTap extends AudioWorkletProcessor {
  constructor() {
    super()
    this.hop = 512
    this.buffer = new Float32Array(this.hop)
    this.filled = 0
  }

  process(inputs) {
    const channel = inputs[0] && inputs[0][0]
    if (!channel) return true
    let offset = 0
    while (offset < channel.length) {
      const take = Math.min(channel.length - offset, this.hop - this.filled)
      this.buffer.set(channel.subarray(offset, offset + take), this.filled)
      this.filled += take
      offset += take
      if (this.filled === this.hop) {
        const full = this.buffer
        this.port.postMessage(full, [full.buffer])
        this.buffer = new Float32Array(this.hop)
        this.filled = 0
      }
    }
    return true
  }
}

registerProcessor("${WORKLET_NAME}", FmTunerTap)
`
