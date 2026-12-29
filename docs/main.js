const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)]
const still = matchMedia('(prefers-reduced-motion: reduce)').matches
const play = v => { if (!still || down) v.play().catch(() => {}) }

// Songs. Picking one swaps the recording
const songs = {
  borderline: ['Borderline', 'Tame Impala', 'Fisheye'],
  birds: ['BIRDS OF A FEATHER', 'Billie Eilish', 'Constellation'],
  dracula: ['Dracula', 'Tame Impala', 'Rush'],
  loser: ['Loser', 'Tame Impala', 'Poster with Scanlines'],
}
const song = $('#song'), screen_ = $('#screen'), glow = $('#glow'), ink = glow.getContext('2d')
let down = false, current = 'borderline'
$$('.rack').forEach(rack => {
  for (const [id, [title, artist]] of Object.entries(songs)) {
    const b = document.createElement('button')
    b.type = 'button'; b.dataset.id = id; b.setAttribute('aria-label', `${title} by ${artist}`)
    b.title = title; b.innerHTML = `<img src="media/k-${id}.webp" width="600" height="600" alt="">`
    b.onclick = () => pick(id)
    rack.append(b)
  }
})
function pick(id) {
  const [title, artist, style] = songs[id], changed = id !== current
  current = id
  $$('.rack button').forEach(b => b.setAttribute('aria-pressed', b.dataset.id === id))
  $('#now').textContent = `${title}, ${artist}`
  if (changed) { song.poster = `media/${id}.jpg`; song.src = `media/${id}.mp4`; play(song) }
}
pick(current)

// The light behind the player is the recording itself, shrunk to a few pixels and blurred
const spill = () => { if (song.readyState > 1) ink.drawImage(song, 0, 0, 32, 18) }
song.addEventListener('loadeddata', spill)
setInterval(() => { if (!song.paused && !document.hidden) spill() }, 120)

// Play clips only while they are on screen
const seen = new IntersectionObserver(items => items.forEach(({ target: v, isIntersecting: on }) => {
  if (on) play(v); else if (v !== song || !down) v.pause()
}), { threshold: 0.2 })
seen.observe(song); seen.observe($('#mini'))

// Playing with sound fills the window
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
  song.muted = !off
  if (off) {
    song.currentTime = 0; song.play(); $('#leave').focus({ preventScroll: true })
  } else {
    if (still) song.pause()
    $('#listen').focus({ preventScroll: true })
  }
}
$('#listen').onclick = () => lights(true)
$('#leave').onclick = () => lights(false)
addEventListener('keydown', e => { if (e.key === 'Escape' && down) lights(false) })
addEventListener('resize', () => { if (down) { screen_.style.transition = 'none'; fit(); screen_.style.transition = '' } })

// Lyric styles. Every clip covers the same ten seconds, so a change of style keeps the song's place.
// They take turns until someone picks one.
const view = $('#view'), tabs = $$('#styles .tabs button'), turn = 3.4
let active = null, shown = false, auto = !still, spent = 0, last = 0
const clip = tab => {
  if (tab.video) return tab.video
  const v = tab.video = document.createElement('video')
  Object.assign(v, { src: `media/${tab.dataset.clip}.mp4`, muted: true, loop: true, playsInline: true, preload: 'auto', width: 1600, height: 900 })
  v.setAttribute('aria-label', `${tab.textContent} style in the app`)
  view.append(v)
  return v
}
function choose(tab) {
  if (tab === active) return
  const old = active, v = clip(tab), next = clip(tabs[(tabs.indexOf(tab) + 1) % tabs.length])
  active = tab; spent = 0
  tabs.forEach(t => {
    t.setAttribute('aria-selected', t === tab); t.tabIndex = t === tab ? 0 : -1
  })
  $('#note').textContent = tab.dataset.note
  // Swap only once the new clip has a frame at the right moment
  const show = () => { if (active !== tab) return v.pause(); $$('video', view).forEach(o => { o.classList.toggle('on', o === v); if (o !== v) o.pause() }) }
  const start = () => {
    v.currentTime = old ? old.video.currentTime : 0
    v.addEventListener('seeked', show, { once: true })
    if (shown) play(v)
  }
  v.readyState ? start() : v.addEventListener('loadeddata', start, { once: true })
}
function tick(now) {
  if (!shown || !auto) return
  spent += Math.min(1, (now - last) / 1000); last = now
  if (spent >= turn) choose(tabs[(tabs.indexOf(active) + 1) % tabs.length])
  requestAnimationFrame(tick)
}
const settle = tab => { auto = false; choose(tab) }
tabs.forEach((t, i) => {
  t.tabIndex = i ? -1 : 0
  t.onclick = () => settle(t)
  t.onkeydown = e => {
    const step = { ArrowDown: 1, ArrowRight: 1, ArrowUp: -1, ArrowLeft: -1 }[e.key]
    if (step) { e.preventDefault(); const n = tabs[(i + step + tabs.length) % tabs.length]; n.focus(); settle(n) }
  }
})
new IntersectionObserver(([e]) => {
  shown = e.isIntersecting
  if (!active) { if (shown) { choose(tabs[0]) } else return }
  if (shown) { play(active.video); last = performance.now(); if (auto) requestAnimationFrame(tick) } else active.video.pause()
}, { threshold: 0.25 }).observe(view)

// Cover effects: drag across the same frame to compare
const compare = $('#compare')
$('input', compare).oninput = e => compare.style.setProperty('--at', `${e.target.value}%`)
$$('#effects button').forEach(b => b.onclick = () => {
  $('#effect').src = `media/f-${b.dataset.img}.webp`
  $$('#effects button').forEach(o => o.setAttribute('aria-pressed', o === b))
})

const trailer = $('#trailer'), film = $('video', trailer)
$('[data-trailer]').onclick = () => { trailer.showModal(); film.play().catch(() => {}) }
trailer.onclose = () => film.pause()

// Offer the right download first
if (/Linux/.test(navigator.userAgent) && !/Android/.test(navigator.userAgent)) {
  const [main, other] = [$('[data-get]:not([data-get=short])'), $('[data-other]')], mac = main.href
  $$('[data-get]').forEach(a => { a.href = other.href })
  other.href = mac
  main.textContent = 'Download for Linux'; other.textContent = 'Get it for Mac'
}

// Count which links get used. The address is read at the click, because Linux visitors get theirs swapped above
const counted = [[/\.dmg$/, 'download-mac'], [/\.AppImage$/, 'download-linux'], [/\/releases$/, 'open-releases'], [/github\.com\/Pranshu640\/afterglow/, 'open-github']]
document.addEventListener('click', e => {
  const link = e.target.closest?.('a[href], [data-trailer]')
  if (!link) return
  const name = link.matches('[data-trailer]') ? 'watch-trailer' : counted.find(([address]) => address.test(link.href))?.[1]
  if (name) window.goatcounter?.count?.({ path: name, title: name, event: true })
})
