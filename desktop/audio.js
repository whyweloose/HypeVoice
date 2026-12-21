// Fixed 20 ms frames, mono PCM16 at 16 kHz on the wire.
class Voice extends AudioWorkletProcessor {
  constructor() {
    super()
    this.frame = new Int16Array(320)
    this.index = this.phase = this.sum = this.count = 0
    this.peers = new Map()
    this.port.onmessage = ({data:{id, samples, gain}}) => {
      if (!this.peers.has(id)) this.peers.set(id, {queue:[], pos:0, ready:false})
      const peer = this.peers.get(id)
      if (peer.queue.length >= 24) peer.queue.shift()
      peer.queue.push({samples,gain})
      if (peer.queue.length >= 6) peer.ready = true
    }
  }
  process(inputs, outputs) {
    const input = inputs[0][0], out = outputs[0][0]
    if (input) for (const value of input) {
      this.sum += value
      this.count++
      this.phase += 16000
      if (this.phase >= sampleRate) {
        this.phase -= sampleRate
        this.frame[this.index++] = Math.max(-32768, Math.min(32767, this.sum / this.count * 32767))
        this.sum = this.count = 0
        if (this.index === 320) {
          this.port.postMessage(this.frame)
          this.index = 0
        }
      }
    }
    for (const [id, peer] of this.peers) {
      if (!peer.ready) continue
      for (let i=0; i<out.length; i++) {
        const {samples,gain} = peer.queue[0]
        out[i] += samples[Math.floor(peer.pos)] * gain / 32768
        peer.pos += 16000 / sampleRate
        if (peer.pos >= 320) {
          peer.pos -= 320
          peer.queue.shift()
          if (!peer.queue.length) {
            this.peers.delete(id)
            break
          }
        }
      }
    }
    return true
  }
}
registerProcessor('voice', Voice)
