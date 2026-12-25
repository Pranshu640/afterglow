const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)]
const root = document.documentElement, still = matchMedia('(prefers-reduced-motion: reduce)').matches

// Edge light colors, one set per cover: top, left, right, bottom
const light = {
  0: ['#b06a9c', '#d9708a', '#a566b0', '#4a3f9a'],
  3: ['#ff8a3c', '#ff6414', '#ff6414', '#ffb07a'],
  6: ['#ff5a9d', '#f7418a', '#f7418a', '#a83f86'],
  9: ['#c7ddd4', '#9fc4b8', '#9fc4b8', '#4e6f69'],
  12: ['#7b86ff', '#4453e6', '#4453e6', '#2a37a8'],
}
const paint = key => ['--top', '--left', '--right', '--bottom'].forEach((v, i) => root.style.setProperty(v, light[key][i]))

// The sun sets behind the mountains as you leave the first screen
const scene = $('.scene')
let queued = false
function dusk() {
  queued = false
  const p = Math.min(1, scrollY / (innerHeight * 0.8))
  scene.style.setProperty('--set', `${p * scene.offsetHeight * 0.3}px`)
  scene.style.setProperty('--dusk', (p * 0.55).toFixed(3))
}
if (!still) addEventListener('scroll', () => { if (!queued) { queued = true; requestAnimationFrame(dusk) } }, { passive: true })

// Play clips only while they are on screen
const seen = new IntersectionObserver(items => items.forEach(({ target: v, isIntersecting: on }) => {
  if (on && !still) v.play().catch(() => {}); else if (v !== song || !down) v.pause()
}), { threshold: 0.25 })

// Lights down: the player fills the window and the edge light follows the real audio
const song = $('#song'), screen_ = $('#screen'), edge = $('.edge')
let down = false, audio, meter, bins, level = 0
function hear() {
  if (audio) return audio.resume()
  audio = new AudioContext()
  meter = audio.createAnalyser(); meter.fftSize = 1024
  bins = new Uint8Array(meter.fftSize)
  audio.createMediaElementSource(song).connect(meter).connect(audio.destination)
}
function draw() {
  if (!down) return edge.style.removeProperty('--level')
  meter.getByteTimeDomainData(bins)
  let sum = 0
  for (const v of bins) sum += (v - 128) ** 2
  // Quick to rise, slow to fall, like a lamp warming up
  const now = Math.min(1, Math.sqrt(sum / bins.length) / 34)
  level += (now - level) * (now > level ? 0.35 : 0.06)
  edge.style.setProperty('--level', level.toFixed(3))
  requestAnimationFrame(draw)
}
function fit() {
  screen_.style.transform = ''
  if (!down) return
  const b = screen_.getBoundingClientRect(), k = Math.min(innerWidth / b.width, innerHeight / b.height)
  screen_.style.transform = `translate(${innerWidth / 2 - b.left - b.width / 2}px,${innerHeight / 2 - b.top - b.height / 2}px) scale(${k})`
}
function lights(off) {
  down = off
  fit()
  document.body.classList.toggle('lights-down', off)
  $$('.dimmable').forEach(e => { e.inert = off })
  song.muted = !off; song.loop = !off
  if (off) {
    paint(0); hear(); song.currentTime = 0; song.play(); requestAnimationFrame(draw); $('#leave').focus({ preventScroll: true })
  } else {
    if (still) song.pause(); else song.play().catch(() => {})
    $('#listen').focus({ preventScroll: true })
  }
}
$('#listen').onclick = () => lights(true)
$('#leave').onclick = () => lights(false)
song.onended = () => lights(false)
addEventListener('keydown', e => { if (e.key === 'Escape' && down) lights(false) })
addEventListener('resize', () => { if (down) { screen_.style.transition = 'none'; fit(); screen_.style.transition = '' } })

// Lyric styles
const tabs = $$('.tabs button'), style = $('#style')
function choose(tab) {
  tabs.forEach(t => { t.setAttribute('aria-selected', t === tab); t.tabIndex = t === tab ? 0 : -1 })
  const at = style.currentTime
  style.src = `media/${tab.dataset.clip}.mp4`
  // Keep the same moment of the song so the styles can be compared
  style.onloadedmetadata = () => { style.currentTime = at; if (!still) style.play().catch(() => {}) }
  style.load()
  $('#note').textContent = tab.dataset.note
}
tabs.forEach((t, i) => {
  t.tabIndex = i ? -1 : 0
  t.onclick = () => choose(t)
  t.onkeydown = e => {
    const step = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[e.key]
    if (step) { e.preventDefault(); const n = tabs[(i + step + tabs.length) % tabs.length]; n.focus(); choose(n) }
  }
})

// Covers: one recording with a chapter every three seconds
const covers = $('#covers'), sleeves = $$('.sleeves button')
let chosen = null, shown = 0
function sleeve(key) {
  if (key === shown) return
  shown = key; paint(key)
  sleeves.forEach(b => b.setAttribute('aria-pressed', +b.dataset.at === key))
}
covers.ontimeupdate = () => {
  if (chosen !== null && covers.currentTime > chosen + 2.7) covers.currentTime = chosen + 0.6
  if (!down) sleeve(chosen ?? Math.min(12, Math.floor(covers.currentTime / 3) * 3))
}
covers.onended = () => { covers.currentTime = 0; covers.play() }
sleeves.forEach(b => { b.onclick = () => { chosen = +b.dataset.at; covers.currentTime = chosen + 0.05; sleeve(chosen); if (!still) covers.play().catch(() => {}) } })

const trailer = $('#trailer'), film = $('video', trailer)
$('[data-trailer]').onclick = () => { trailer.showModal(); film.play().catch(() => {}) }
trailer.onclose = () => film.pause()

;[song, style, covers, $('#mini')].forEach(v => seen.observe(v))
