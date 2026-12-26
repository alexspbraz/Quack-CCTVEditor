const $ = id => document.getElementById(id)
const send = (type, data = {}) => fetch(`https://${GetParentResourceName()}/ui`, { method: 'POST', body: JSON.stringify({ type, ...data }) })

let panelKey = 'Tab', teleport = true

// Menu texts. The English text is the key: Config.Messages can give another text for it, with %s and %d
// standing for the values in order. A translation with another number of them is ignored.
let messages = {}
function t(text, ...args) {
  const count = s => (s.match(/%[sd]/g) || []).length
  const custom = messages[text]
  const out = typeof custom === 'string' && count(custom) === count(text) ? custom : text
  let i = 0
  return out.replace(/%[sd]/g, () => (i < args.length ? args[i++] : ''))
}
// the texts written in index.html: text, placeholders, tooltips and labels, translated once
let staticDone = false
function translateStatic() {
  if (staticDone) return
  staticDone = true
  const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT)
  const nodes = []
  while (walker.nextNode()) nodes.push(walker.currentNode)
  for (const node of nodes) {
    const key = node.nodeValue.trim()
    if (key && typeof messages[key] === 'string') node.nodeValue = node.nodeValue.replace(key, t(key))
  }
  for (const node of document.querySelectorAll('[title],[placeholder],[aria-label]')) {
    for (const attr of ['title', 'placeholder', 'aria-label']) if (node.hasAttribute(attr)) node.setAttribute(attr, t(node.getAttribute(attr)))
  }
}
let cameras = [], presets = {}, learned = {}, nearby = [], session = null, defaultFov = 50, startIdSet = false, types = [], tab = 'nearby'
const selected = new Set()
let previewed = false // the Export tab has asked for its preview since it was opened
let photos = { width: 1280, height: 720, format: 'image/webp', quality: 0.75 }
const PHOTO_SIZES = [[426, 240], [640, 360], [854, 480], [1280, 720], [1920, 1080]]
// the Photos tab exists only when screenshot-basic is started; the resolution list holds the configured size too
// the file name the server will give a camera (same rules as Camera.photoName); null when the pattern leaves nothing
function photoFile(c) {
  const named = photos.names && c.id && photos.names[c.id]
  if (typeof named === 'string') return named.replace(/[^A-Za-z0-9_-]/g, '') ? named.replace(/[^A-Za-z0-9_-]/g, '') + '.' + photos.ext : null
  if (photos.onlyNamed) return null
  const clean = v => String(v ?? '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '')
  const name = String(photos.name).replace(/\{(\w+)\}/g, (_, k) => ['id', 'uid', 'label', 'group', 'type'].includes(k) ? clean(c[k]) : '').replace(/[^A-Za-z0-9_-]/g, '')
  return name ? name + '.' + photos.ext : null
}
// which ticked cameras get a picture: the first one for each file name, the others are skipped
function renderPhotoList() {
  const seen = new Map(), items = []
  for (const c of cameras) {
    if (!selected.has(c.uid)) continue
    const file = photoFile(c), first = file && seen.get(file)
    if (file && !first) seen.set(file, c)
    items.push(el('li', { className: file && !first ? '' : 'skipped' },
      el('span', {}, file || t('no file name')),
      el('span', { className: 'who' }, (c.id ? '#' + c.id + ' ' : '') + (c.label || '') + (first ? ', ' + t('same file as #%s', first.id ?? '?') : ''))))
  }
  $('photoList').replaceChildren(...items)
}
function setupPhotos() {
  const sizes = PHOTO_SIZES.some(([w, h]) => w === photos.width && h === photos.height) ? PHOTO_SIZES : [...PHOTO_SIZES, [photos.width, photos.height]].sort((a, b) => a[1] - b[1])
  const select = $('photoSize'), keep = select.value
  select.replaceChildren(...sizes.map(([w, h]) => Object.assign(document.createElement('option'), { value: w + 'x' + h, textContent: h + 'p (' + w + 'x' + h + ')' })))
  select.value = [...select.options].some(o => o.value === keep) ? keep : photos.width + 'x' + photos.height
  $('photoNeeds').hidden = photos.available
  $('photoNeeds').textContent = t('Photos need the screenshot-basic resource to be started')
  $('photoBody').hidden = !photos.available
  $('photoKey').hidden = $('photoKeyText').hidden = !photos.available
}
// the menu's own settings survive a restart of the game: tab, sorting, filters, the action for ticked cameras
let looked = false // the saved menu settings are read once the config is known
const LOOK = 'quackcctv.look'
const wanted = { group: '', type: '' } // filters to put back once their lists exist
function saveLook() {
  if (!remember) return
  try {
    localStorage.setItem(LOOK, JSON.stringify({ tab, byDistance: $('byDistance').checked, group: $('groupFilter').value, type: $('typeFilter').value, action: $('tickedAction').value }))
  } catch {}
}
function loadLook() {
  try {
    const v = JSON.parse(localStorage.getItem(LOOK) || '{}')
    if (['nearby', 'saved', 'presets', 'export', 'photos'].includes(v.tab)) tab = v.tab
    if (typeof v.byDistance === 'boolean') $('byDistance').checked = v.byDistance
    if (typeof v.group === 'string') wanted.group = v.group
    if (typeof v.type === 'string') wanted.type = v.type
    if (['group', 'type', 'name', 'jobs', 'limits'].includes(v.action)) $('tickedAction').value = v.action
  } catch {}
}
let undo = false // name of the last bulk action that can be undone
let typeColours = ['#888'], remember = true // from Config.TypeColours and Config.RememberMenu
const typeColour = t => typeColours[types.indexOf(t) % typeColours.length]
let problems = null // uid -> what is wrong, while the list shows only cameras with a problem

// [section, field, text, small step, slider half-range around the opened value (0 = fixed range), min, max]
const fields = [
  ['position', 'ox', 'Left / right', 0.01, 3], ['position', 'oy', 'Back / forward', 0.01, 3], ['position', 'oz', 'Down / up', 0.01, 3],
  ['angle', 'rz', 'Turn', 0.1, 0, -180, 180], ['angle', 'rx', 'Tilt', 0.1, 0, -89, 89], ['angle', 'ry', 'Roll', 0.1, 0, -180, 180],
  ['zoom', 'fov', 'Zoom (FOV)', 0.1, 0, 1, 130], ['zoomLimits', 'minFov', 'Closest allowed', 0.1, 0, 1, 130], ['zoomLimits', 'maxFov', 'Widest allowed', 0.1, 0, 1, 130],
  ['limits', 'minTilt', 'Lowest tilt', 0.1, 0, -89, 89], ['limits', 'maxTilt', 'Highest tilt', 0.1, 0, -89, 89],
  ['limits', 'minTurn', 'Turn right', 1, 0, -180, 0], ['limits', 'maxTurn', 'Turn left', 1, 0, 0, 180],
]
const inputs = {}

function el(tag, props = {}, ...children) {
  const node = Object.assign(document.createElement(tag), props)
  node.append(...children)
  return node
}
const button = (text, onclick) => el('button', { textContent: t(text), onclick })
// two clicks to delete: the game browser has no reliable confirm()
function danger(text, run) {
  const b = button(text, () => {
    if (b.classList.contains('armed')) return run()
    b.classList.add('armed')
    b.textContent = t('Sure?')
  })
  b.classList.add('danger')
  b.title = t('Delete')
  return b
}

function buildFields() {
for (const [section, field, key, step, half, min, max] of fields) {
  const text = t(key)
  const range = el('input', { type: 'range', step })
  const number = el('input', { type: 'number', step })
  range.onpointerup = () => range.blur() // so the arrow keys go back to the camera
  range.setAttribute('aria-label', text)
  number.setAttribute('aria-label', text)
  range.oninput = () => { number.value = range.value; send('set', { field, value: Number(range.value) }) }
  number.onchange = () => { if (number.value !== '') send('set', { field, value: Number(number.value) }) }
  const reset = el('button', { className: 'icon', title: t('Reset %s', text), onclick: () => send('reset', { field }) })
  reset.setAttribute('aria-label', t('Reset %s', text))
  reset.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 12a8 8 0 1 0 2.5-5.8"/><path d="M4 3v5h5"/></svg>'
  $(section).append(el('div', { className: 'row slider' }, el('span', { textContent: text }), range, number, reset))
  inputs[field] = { range, number, half, min, max, digits: step < 0.1 ? 2 : 1 } // one format per kind of value
}
}

const f = (n, d = 2) => Number(n).toFixed(d)

const jobsText = jobs => Object.keys(jobs || {}).sort().map(n => jobs[n] ? `${n}:${jobs[n]}` : n).join(', ')

let format = []
const exportData = () => ({ uids: selected.size ? [...selected] : undefined, startId: Number($('startId').value) })
function renderFormat() {
  $('fields').replaceChildren(...format.map(choice => {
    const box = el('input', { type: 'checkbox', checked: choice.on, disabled: !!choice.locked })
    box.onchange = () => {
      choice.on = box.checked
      send('exportTicks', { ...exportData(), ticks: Object.fromEntries(format.map(c => [c.id, c.on])) })
    }
    return el('label', {}, box, choice.name)
  }))
}
$('resetFields').onclick = () => send('resetExportTicks', exportData())
$('jobsTicked').onclick = () => send('setJobs', { uids: [...selected], jobs: $('newJobs').value })

function renderSession() {
  $('editor').hidden = !session || session.preview
  $('lists').hidden = !!session && !session.preview
  $('stop').hidden = !(session && session.preview)
  $('stepper').hidden = !session || !cameras.length
  $('stepBack').textContent = '\u2039 ' + t(problems ? 'Previous problem' : 'Previous camera')
  $('stepOn').textContent = t(problems ? 'Next problem' : 'Next camera') + ' \u203a'
  $('mode').textContent = session && session.preview ? t('Viewing %s', session.id ? '#' + session.id : session.label || '') : session ? (session.id ? t('Editing #%d', session.id) : session.uid ? t('Editing a saved camera') : t('New camera')) + (session.dirty ? t(', not saved') : '') : ''
  for (const b of document.querySelectorAll('[data-step]')) {
    b.disabled = !!(session && session.dirty && !session.preview)
    b.title = b.disabled ? t('Unsaved changes: use Save + next, or More > Undo all changes') : ''
  }
  if (!session) return renderLists()
  const c = session.cam, o = session.origin
  $('info').textContent = session.model || t('No prop')
  $('source').textContent = session.source ? t('Started from: %s', session.source) : ''
  $('details').textContent = t('Camera %s, %s, %s. Prop %s, %s, %s, rotation %s, %s, %s', f(c.x, 3), f(c.y, 3), f(c.z, 3), f(o.x, 3), f(o.y, 3), f(o.z, 3), f(o.rx || 0), f(o.ry || 0), f(o.h))
  $('hudValues').replaceChildren(...[['Turn', f(c.rz, 1)], ['Tilt', f(c.rx, 1)], ['Zoom', f(c.fov, 1)], ['Height', f(session.offset.z, 2)]]
    .map(([name, value]) => el('span', {}, t(name), el('b', { textContent: value }))))
  const differs = Math.abs(c.fov - defaultFov) > 0.05
  $('fovWarn').hidden = !differs
  $('fovWarn').textContent = t('Zoom %s differs from the default %s. The export adds a fov field, and your CCTV script shows it only if it reads it.', f(c.fov, 1), f(defaultFov, 1))
  const values = { ox: session.offset.x, oy: session.offset.y, oz: session.offset.z, rx: c.rx, ry: c.ry, rz: c.rz, fov: c.fov, minFov: c.minFov, maxFov: c.maxFov, minTilt: c.minTilt, maxTilt: c.maxTilt, minTurn: c.minTurn, maxTurn: c.maxTurn }
  for (const [field, { range, number, half, min, max, digits }] of Object.entries(inputs)) {
    if (document.activeElement !== range) {
      range.min = half ? Math.floor(values[field]) - half : min
      range.max = half ? Math.ceil(values[field]) + half : max
      range.value = values[field]
    }
    if (document.activeElement !== number) number.value = f(values[field], digits)
  }
  if (document.activeElement !== $('label')) $('label').value = session.label || ''
  if (document.activeElement !== $('group')) $('group').value = session.group || ''
  $('type').value = session.type || ''
  if (document.activeElement !== $('jobs')) $('jobs').value = jobsText(session.jobs)
  $('canRotate').checked = c.canRotate
  $('isOnline').checked = session.isOnline
  $('view').textContent = t(session.viewing ? 'Normal view' : 'Camera view')
  $('modelPresets').hidden = !session.model
  $('move').hidden = !session.viewing
  $('sessionPresets').replaceChildren(...presetRows(session.model, true))
  renderQuick(session.model)
}

function presetRow(model, p, inSession) {
  const auto = p.count !== undefined
  const hasDefault = (presets[model] || []).some(x => x.default)
  const buttons = el('div', { className: 'buttons' })
  if (auto) {
    if (hasDefault) buttons.append(button('Use usual view', () => send('defaultPreset', { model })))
  } else {
    if (inSession) buttons.append(button('Overwrite', () => send('savePreset', { name: p.name })))
    buttons.append(p.default ? button('Unset default', () => send('defaultPreset', { model }))
      : button('Make default', () => send('defaultPreset', { model, name: p.name })),
    danger('Delete', () => send('deletePreset', { model, name: p.name })))
  }
  const used = auto ? !hasDefault : p.default
  if (!inSession && used) buttons.append(button('Add all nearby', () => send('applyAll', { model })))
  const count = (n, word) => `${n} ${t(n === 1 ? word : word + 's')}`
  const title = auto ? t('Usual view') : p.name
  const from = auto ? t('Average of %s', [p.count && count(p.count, 'saved camera'), p.presetCount && count(p.presetCount, 'preset')].filter(Boolean).join(t(' and '))) : ''
  const zoom = p.minFov ? t(', from %s to %s', f(p.minFov, 1), f(p.maxFov, 1)) : ''
  return el('li', {}, el('b', { textContent: title }),
    el('small', { textContent: [inSession ? '' : model, used ? t('used for new props') : ''].filter(Boolean).join(', ') }),
    ...(from ? [el('small', { textContent: from })] : []),
    el('small', { className: 'nums' }, ...[[t('Turn'), f(p.headingOffset, 1)], [t('Tilt'), f(p.pitch, 1)], [t('Roll'), f(p.roll, 1)], [t('Zoom'), f(p.fov, 1) + zoom],
      [t('Offset'), `${f(p.offset.x)}, ${f(p.offset.y)}, ${f(p.offset.z)}`]].flatMap(([k, v]) => [el('span', { textContent: k }), el('span', { textContent: v })])), buttons)
}

// one click loads a preset
function renderQuick(model) {
  const list = [
    ...(learned[model] ? [button('Usual view', () => send('applyPreset', { learned: true }))] : []),
    ...(presets[model] || []).map(p => button(p.default ? t('%s (default)', p.name) : p.name, () => send('applyPreset', { name: p.name }))),
  ]
  $('quick').replaceChildren(el('span', { textContent: t('Presets') }),
    ...(list.length ? list : [el('small', { textContent: t(model ? 'None for this model yet' : 'No prop attached') })]))
}

const presetRows = (model, inSession) =>
  [...(learned[model] ? [learned[model]] : []), ...(presets[model] || [])].map(p => presetRow(model, p, inSession))

const empty = text => el('li', { className: 'empty', textContent: t(text) })

const ordered = () => [...cameras].sort($('byDistance').checked ? (a, b) => a.near - b.near : (a, b) => (a.id || 1e9) - (b.id || 1e9))

const shown = () => {
  const words = $('search').value.trim().toLowerCase()
  return ordered()
    .filter(c => !$('groupFilter').value || (c.group || '\n') === $('groupFilter').value) // '\n' is "no group"
    .filter(c => !problems || problems.has(c.uid))
    .filter(c => !$('typeFilter').value || (c.type || '\n') === $('typeFilter').value)
    .filter(c => `${c.id || ''} ${c.label || ''} ${c.model || ''} ${c.group || ''} ${c.type || ''}`.toLowerCase().includes(words))
}

// the camera before or after the open one, in the order and search filter of My cameras
function neighbour(dir) {
  let list = shown()
  // a search left over from before must not make a step jump somewhere else
  if (session.uid && !list.some(c => c.uid === session.uid)) list = ordered()
  const at = list.findIndex(c => c.uid === session.uid)
  const next = list[at < 0 ? (dir > 0 ? 0 : list.length - 1) : (at + dir + list.length) % list.length]
  return next && next.uid
}

const groupNames = () => [...new Set(cameras.map(c => c.group).filter(Boolean))].sort((a, b) => a.localeCompare(b))

// the type lists follow Config.Types; the filter also shows how many cameras each holds
function renderTypes() {
  const was = $('typeFilter').value || wanted.type, wasMove = $('moveType').value, wasNew = $('newType').value
  wanted.type = ''
  const count = t => cameras.filter(c => c.type === t).length
  const choices = first => [el('option', { value: '', textContent: t(first) }), ...types.map(t => el('option', { value: t, textContent: t }))]
  $('type').replaceChildren(...choices('None'))
  $('moveType').replaceChildren(...choices('No type (removes)'))
  $('moveType').value = wasMove
  $('newType').replaceChildren(...choices('No type'))
  $('newType').value = wasNew
  $('typeFilter').replaceChildren(el('option', { value: '', textContent: t('All types') }),
    ...types.map(t => el('option', { value: t, textContent: `${t} (${count(t)})` })),
    el('option', { value: '\n', textContent: t('No type') }))
  $('typeFilter').value = was
  if ($('typeFilter').selectedIndex < 0) $('typeFilter').value = ''
  $('type').value = session && session.type || ''
}

function renderGroups() {
  const names = groupNames(), was = $('groupFilter').value || wanted.group
  wanted.group = ''
  $('groups').replaceChildren(...names.map(name => el('option', { value: name })))
  const count = name => cameras.filter(c => c.group === name).length
  $('groupFilter').replaceChildren(el('option', { value: '', textContent: t('All groups') }),
    ...names.map(name => el('option', { value: name, textContent: `${name} (${count(name)})` })),
    ...(names.length ? [el('option', { value: '\n', textContent: t('No group') })] : []))
  $('groupFilter').value = was
  if ($('groupFilter').selectedIndex < 0) $('groupFilter').value = ''
}

// group headings exist only in distance order over all groups
const headed = list => $('byDistance').checked && !$('groupFilter').value && list.some(c => c.group)
const opened = new Set() // groups start shut; by name, '' is "No group"
// a search opens every group, or its matches could not be seen
const foldable = list => headed(list) && !$('search').value.trim() && !problems

// a wider view must not fold away, and so untick, what was ticked in the narrower one
function widen() {
  for (const c of cameras) if (selected.has(c.uid)) opened.add(c.group || '')
  renderSaved()
  saveLook()
}

const allTicked = list => list.length > 0 && list.every(c => selected.has(c.uid))

function exportCount() {
  const list = shown() // closed groups count: Tick all ticks every camera that matches
  $('tickAll').textContent = t('Tick all (%d)', list.length)
  $('tickAll').disabled = !list.length || allTicked(list)
  $('untickAll').disabled = !selected.size
  $('exportSelected').textContent = t('Export ticked (%d)', selected.size)
  $('exportSelected').disabled = !selected.size
  $('exportSelected').hidden = !selected.size // one Export button until something is ticked
  $('tickedTitle').textContent = t('%d ticked: set', selected.size)
  $('ticked').hidden = !selected.size // nothing to act on, nothing to show
  $('exportAll').disabled = !cameras.length
  $('undo').disabled = !undo
  $('undo').textContent = undo ? t('Undo %s', undo) : t('Undo')
  $('exportByType').disabled = !cameras.length
  $('jobsTicked').textContent = t('Jobs ticked (%d)', selected.size)
  $('jobsTicked').disabled = !selected.size
  $('move2group').textContent = t('Group ticked (%d)', selected.size)
  $('move2group').disabled = !selected.size
  $('move2type').textContent = t('Type ticked (%d)', selected.size)
  $('move2type').disabled = !selected.size
  $('rename').textContent = t('Name ticked (%d)', selected.size)
  $('rename').disabled = $('renumberNames').disabled = !selected.size
  $('rename').classList.remove('armed')
  $('exportInfo').textContent = selected.size ? t('%d cameras ticked: only these are exported', selected.size) : t('No cameras ticked: all cameras are exported')
  if (tab === 'export' && !previewed) send('preview', exportData())
  previewed = tab === 'export'
  $('photoInfo').textContent = t('%d cameras ticked. Tick them in My cameras', selected.size)
  $('photoPreview').disabled = $('photoGo').disabled = !selected.size || !photos.available
  renderPhotoList()
  $('deleteTicked').textContent = t('Delete ticked (%d)', selected.size)
  $('deleteTicked').disabled = !selected.size
  $('deleteTicked').classList.remove('armed')
  $('numberGroups').textContent = t('Number by type')
  $('numberGroups').disabled = !cameras.some(c => c.group || c.type)
  $('numberGroups').classList.remove('armed')
}

// in number order, a camera trades numbers with the one above or below it
function moveButton(up, c, other) {
  const title = up ? t('Move up') : t('Move down')
  const b = el('button', { textContent: up ? '\u25b2' : '\u25bc', className: 'move', title, disabled: !other || !c.id || !other.id })
  b.setAttribute('aria-label', title)
  b.onclick = () => send('swap', { a: c.uid, b: other.uid })
  return b
}

function renderSaved() {
  renderGroups()
  renderTypes()
  const list = shown()
  // a camera the filters hide is unticked, so no button acts on one you cannot find; one in a closed group stays
  const visible = new Set(list.map(c => c.uid))
  for (const uid of selected) if (!visible.has(uid)) selected.delete(uid)
  document.querySelector('[data-tab=saved]').textContent = t('My cameras (%d)', cameras.length)
  exportCount()
  // in distance order a group's cameras are together, so it is named once above them
  const titled = headed(list), folds = foldable(list)
  let group = null
  $('saved').replaceChildren(...(list.length ? list.flatMap((c, i) => {
    const head = []
    if (titled && (c.group || '') !== group) {
      const name = group = c.group || ''
      const members = list.filter(x => (x.group || '') === name), ticked = members.filter(x => selected.has(x.uid)).length
      const title = button(t('%s (%d)', name || t('No group'), members.length) + (ticked ? t(', %d ticked', ticked) : ''),
        () => { opened.delete(name) || opened.add(name); renderSaved() })
      title.disabled = !folds
      title.setAttribute('aria-expanded', !folds || opened.has(name))
      const all = el('input', { type: 'checkbox', checked: ticked === members.length, title: t('Tick or untick every camera of this group'), ariaLabel: t('Tick the group') })
      all.indeterminate = ticked > 0 && ticked < members.length
      all.onchange = () => { for (const x of members) all.checked ? selected.add(x.uid) : selected.delete(x.uid); renderSaved() }
      head.push(el('li', { className: 'heading' }, all, title))
    }
    if (folds && !opened.has(c.group || '')) return head
    const box = el('input', { type: 'checkbox', checked: selected.has(c.uid) })
    box.onchange = () => { box.checked ? selected.add(c.uid) : selected.delete(c.uid); exportCount() }
    const notes = [c.label || t('No name'), t(c.isOnline ? 'online' : 'offline'), c.model || t('no prop matched yet'), c.group ? t('group %s', c.group) : '', c.jobs ? t('jobs %s', jobsText(c.jobs)) : '', c.auto ? t('not learned from yet') : ''].filter(Boolean).join(', ')
    const tags = [titled || $('groupFilter').value ? '' : c.group, c.auto ? t('to redo') : '', c.model ? '' : t('no prop'), problems && problems.get(c.uid)?.why].filter(Boolean).join(', ')
    return [...head, el('li', { className: 'line' },
      el('label', { className: 'title', title: notes }, box, el('span', { className: c.isOnline ? 'dot' : 'dot off' }),
        el('span', { className: 'number', textContent: c.id || t('new') }), el('span', { className: 'name' }, el('b', { textContent: c.label || t('No name') }), ...(c.type ? [Object.assign(el('i', { className: 'chip', textContent: c.type }), { style: `background:${typeColour(c.type)}` })] : []), ...(tags ? [el('small', { textContent: tags })] : []))),
      el('div', { className: 'buttons' }, ...($('byDistance').checked ? [] : [moveButton(true, c, list[i - 1]), moveButton(false, c, list[i + 1])]), ...(problems?.get(c.uid)?.kinds?.number ? [Object.assign(button('Renumber', () => send('fixNumber', { uid: c.uid })), { title: t('Gives it a free number (in its type\'s gap if it has a type)') })] : []), button('Edit', () => send('edit', { uid: c.uid, go: true })),
        button('View', () => send('edit', { uid: c.uid, preview: true, go: true })),
        ...(teleport ? [button('Go to', () => send('teleport', { uid: c.uid }))] : []),
        danger('\u00d7', () => { selected.delete(c.uid); send('delete', { uid: c.uid }) })))]
  }) : [empty(cameras.length ? 'Nothing matches the search' : 'Nothing saved yet. Use Import below, or save a camera.')]))
  for (const b of $('saved').querySelectorAll('.danger')) b.setAttribute('aria-label', t('Delete'))
}

// on its own: a scan every few seconds must not rebuild the other lists and undo a "Sure?"
function renderNearby() {
  $('nearby').replaceChildren(...(nearby.length ? nearby.map(n => el('li', {
    className: 'line',
    title: t('At %s, %s, %s', f(n.origin.x), f(n.origin.y), f(n.origin.z)) + (n.hash !== undefined ? t(', hash %s', n.hash) : ''),
  },
    el('span', { className: 'title' }, el('b', { textContent: t('%s (%s m)', n.model || t('map point'), f(n.distance, 1)) })),
    el('div', { className: 'buttons' }, button('Edit', () => send('edit', { key: n.key })),
      button('View', () => send('edit', { key: n.key, preview: true }))))) : [empty('No camera props found nearby. Get closer, use Find in world, or start one from your view.')]))
}

function renderLists() {
  for (const page of document.querySelectorAll('[data-page]')) page.hidden = page.dataset.page !== tab
  for (const b of document.querySelectorAll('[data-tab]')) b.classList.toggle('active', b.dataset.tab === tab)

  renderNearby()
  renderSaved()

  const models = [...new Set([...Object.keys(learned), ...Object.keys(presets)])]
  const rows = models.flatMap(model => presetRows(model, false))
  $('presets').replaceChildren(...(rows.length ? rows : [empty('Nothing yet. Save a camera on a prop and its model gets a usual view.')]))
}

for (const b of document.querySelectorAll('[data-send]')) b.onclick = () => send(b.dataset.send)
for (const b of document.querySelectorAll('[data-reset]')) b.onclick = () => send('reset', { field: b.dataset.reset })
for (const b of document.querySelectorAll('[data-tab]')) b.onclick = () => { tab = b.dataset.tab; renderLists(); saveLook() }
for (const b of document.querySelectorAll('[data-turn]')) b.onclick = () => send('set', { field: 'rz', value: session.cam.rz + Number(b.dataset.turn) })
for (const b of document.querySelectorAll('[data-pitch]')) b.onclick = () => send('set', { field: 'rx', value: Number(b.dataset.pitch) })
for (const b of document.querySelectorAll('[data-step]')) b.onclick = () => {
  const uid = neighbour(Number(b.dataset.step))
  if (!uid) return
  send('edit', { uid, preview: !!session.preview, go: true })
  session.uid = uid // a second click before the reply goes one further
}
$('saveNext').onclick = () => send('saveNext', { uid: neighbour(1) })
$('label').oninput = () => send('set', { field: 'label', value: $('label').value })
$('type').onchange = () => send('set', { field: 'type', value: $('type').value })
$('group').oninput = () => send('set', { field: 'group', value: $('group').value })
$('jobs').oninput = () => send('set', { field: 'jobs', value: $('jobs').value })
$('groupFilter').onchange = widen
$('typeFilter').onchange = widen
$('move2type').onclick = () => send('setType', { uids: [...selected], kind: $('moveType').value }) // not "type": that is the message name
$('byDistance').onchange = widen
// two clicks: this replaces names typed by hand
$('renumberNames').onclick = () => send('renumberNames', { uids: [...selected] })
$('rename').onclick = () => {
  if (!$('newName').value.trim()) return $('newName').focus()
  if (!$('rename').classList.contains('armed')) {
    $('rename').classList.add('armed')
    $('rename').textContent = t(selected.size === 1 ? 'Replace %d name?' : 'Replace %d names?', selected.size)
    return
  }
  send('rename', { uids: [...selected], name: $('newName').value, byNumber: !$('byDistance').checked })
  exportCount()
}
$('newName').oninput = exportCount
$('photoPreview').onclick = () => send('photos', { uids: [...selected], preview: true })
$('photoGo').onclick = () => send('photos', { uids: [...selected] })
$('deleteTicked').onclick = () => {
  if (!selected.size) return
  if (!$('deleteTicked').classList.contains('armed')) {
    $('deleteTicked').classList.add('armed')
    $('deleteTicked').textContent = t(selected.size === 1 ? 'Delete %d camera?' : 'Delete %d cameras?', selected.size)
    return
  }
  send('deleteCameras', { uids: [...selected] })
  selected.clear()
  exportCount()
}
$('numberGroups').onclick = () => {
  if (!$('numberGroups').classList.contains('armed')) {
    $('numberGroups').classList.add('armed')
    $('numberGroups').textContent = t('Replace the numbers of typed and grouped cameras?')
    return
  }
  selected.clear()
  send('numberGroups', { startId: Number($('startId').value) })
  exportCount()
}
$('createNearby').onclick = () => send('createNearby', { group: $('newGroup').value, kind: $('newType').value })
$('move2group').onclick = () => {
  opened.add($('moveGroup').value.trim()) // or the moved cameras vanish under a shut heading
  send('setGroup', { uids: [...selected], group: $('moveGroup').value })
}
for (const id of ['canRotate', 'isOnline']) $(id).onchange = () => send('set', { field: id, value: $(id).checked })
$('savePreset').onclick = () => send('savePreset', { name: $('presetName').value.trim() || 'default' })
$('search').oninput = widen
$('blips').onchange = () => send('blips', { on: $('blips').checked })
$('debug').onchange = () => send('debug', { on: $('debug').checked })
$('tickAll').onclick = () => { for (const c of shown()) selected.add(c.uid); renderSaved() }
$('untickAll').onclick = () => { selected.clear(); renderSaved() }
$('exportSelected').onclick = () => send('export', { uids: [...selected], startId: Number($('startId').value) })
const showAction = () => { for (const row of $('ticked').querySelectorAll('[data-action]')) row.hidden = row.dataset.action !== $('tickedAction').value }
$('tickedAction').onchange = () => { showAction(); saveLook() }
showAction()
$('undo').onclick = () => send('undo')
$('limitsTicked').onclick = () => {
  const limits = {}
  for (const f of ['MinFov', 'MaxFov', 'MinTilt', 'MaxTilt', 'MinTurn', 'MaxTurn']) {
    const v = $('lim' + f).value.trim()
    if (v !== '' && Number.isFinite(Number(v))) limits[f[0].toLowerCase() + f.slice(1)] = Number(v)
  }
  if (!Object.keys(limits).length) return toast(t('Type at least one limit first'))
  send('setLimits', { uids: [...selected], limits })
}
$('checkCameras').onclick = () => send('check')
$('problemAgain').onclick = () => send('check')
$('problemClear').onclick = () => { problems = null; send('problemsOn', { on: false }); renderSaved() }
$('exportByType').onclick = () => send('exportByType', { ...(selected.size ? { uids: [...selected] } : {}), startId: Number($('startId').value) })
$('exportAll').onclick = () => send('export', { startId: Number($('startId').value) })
$('copy').onclick = () => { $('preview').select(); document.execCommand('copy') }

// Tab gives the keys back to the game. keydown+keyup must both land here, so the press that opened the panel is ignored.
let tabDown = false
window.addEventListener('keydown', e => {
  if (e.key === 'Tab') e.preventDefault() // never move focus through the menu
  if (e.key === panelKey) { e.preventDefault(); tabDown = true }
  if (e.key === 'Escape') { if ($('colours').hidden) send('close'); else showColours(false) }
})
window.addEventListener('keyup', e => {
  if (e.key === panelKey && tabDown && session && session.viewing && !session.preview) send('keyboard')
  if (e.key === panelKey) tabDown = false
})

// the mouse on the game view: drag to look, wheel to zoom
const onGame = e => session && session.viewing && !e.target.closest('#panel')
let drag = null
function flushDrag() {
  if (!drag || !drag.queued) return
  drag.queued = false
  if (drag.dx || drag.dy) send('look', { dx: drag.dx / innerHeight, dy: drag.dy / innerHeight, fine: drag.fine })
  drag.dx = drag.dy = 0
}
window.addEventListener('pointerdown', e => {
  if (e.button !== 0 || !onGame(e)) return
  e.preventDefault()
  document.activeElement?.blur()
  document.documentElement.setPointerCapture(e.pointerId)
  drag = { x: e.clientX, y: e.clientY, dx: 0, dy: 0 }
})
window.addEventListener('pointermove', e => {
  if (!drag) return
  drag.dx += e.clientX - drag.x
  drag.dy += e.clientY - drag.y
  Object.assign(drag, { x: e.clientX, y: e.clientY, fine: e.shiftKey })
  if (!drag.queued) { drag.queued = true; requestAnimationFrame(flushDrag) }
})
for (const type of ['pointerup', 'pointercancel']) window.addEventListener(type, () => { flushDrag(); drag = null })
window.addEventListener('wheel', e => { if (onGame(e)) send('zoom', { dir: Math.sign(e.deltaY), fine: e.shiftKey }) })

// while a text box has the keyboard the camera must not move
const isText = node => node.matches?.('textarea, input:not([type]), input[type=search], input[type=number]')
window.addEventListener('focusin', e => { if (isText(e.target)) send('typing', { on: true }) })
window.addEventListener('focusout', e => { if (isText(e.target)) send('typing', { on: false }) })

// look and key names from config.lua
// accent colour: the player's own pick, else the server's (config.lua)
const hex = c => /^#[0-9a-f]{6}$/i.test(c || '')
const ACCENT = 'quackcctv.accent', SWATCHES = ['#ff7ac8', '#ff6b6b', '#ff9f43', '#f5c542', '#5fd17a', '#3fd0c9', '#5aa9ff', '#a98bff']
const readable = c => { const [r, g, b] = [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16) / 255).map(v => v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4); return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.18 ? '#14080f' : '#ffffff' }
let serverLook = {}
const picked = () => { try { const c = localStorage.getItem(ACCENT); return hex(c) ? c : null } catch { return null } }
function paint(preview) {
  const root = document.documentElement.style, own = preview || picked(), accent = own || serverLook.accent
  for (const v of ['--pink', '--pink-hover', '--ink']) root.removeProperty(v)
  // the shipped pink keeps the stylesheet's lighter hover
  if (hex(accent) && accent.toLowerCase() !== '#ff7ac8') for (const v of ['--pink', '--pink-hover']) root.setProperty(v, accent)
  const ink = own ? readable(own) : serverLook.accentText
  if (hex(ink)) root.setProperty('--ink', ink)
  if (hex(accent) && document.activeElement !== $('hex')) $('hex').value = accent.toLowerCase()
  if (hex(accent) && document.activeElement !== $('hue')) $('hue').value = toHue(accent)
  for (const b of $('swatches').children) { const on = b.dataset.c === String(accent || SWATCHES[0]).toLowerCase(); b.classList.toggle('on', on); b.setAttribute('aria-pressed', on) }
}
function pick(c) {
  try { c ? localStorage.setItem(ACCENT, c.toLowerCase()) : localStorage.removeItem(ACCENT) } catch {}
  paint()
}
for (const c of SWATCHES) {
  const b = Object.assign(document.createElement('button'), { title: c, onclick: () => pick(c) })
  b.dataset.c = c; b.style.background = b.style.color = c; b.setAttribute('aria-label', c)
  // pointing at a colour shows it on the whole menu; only a click keeps it
  b.onpointerenter = () => paint(c)
  b.onpointerleave = () => paint()
  $('swatches').append(b)
}
// the rainbow strip: one lightness, so any pick stays readable on the dark menu
const fromHue = h => '#' + [0, 8, 4].map(n => { const k = (n + h / 30) % 12; return Math.round(255 * (0.68 - 0.272 * Math.max(-1, Math.min(k - 3, 9 - k, 1)))).toString(16).padStart(2, '0') }).join('')
function toHue(c) {
  const [r, g, b] = [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16))
  const max = Math.max(r, g, b), d = max - Math.min(r, g, b)
  if (!d) return 0
  const h = max === r ? (g - b) / d : max === g ? (b - r) / d + 2 : (r - g) / d + 4
  return Math.round(h * 60 + 360) % 360
}
$('hue').oninput = e => paint(fromHue(Number(e.target.value)))
$('hue').onchange = e => pick(fromHue(Number(e.target.value)))
const showColours = show => {
  const box = $('colours'), button = $('colour')
  box.hidden = !show
  button.setAttribute('aria-expanded', show)
  if (!show) { paint(); return }
  paint()
  // centred under the button, kept inside the menu
  const menu = box.offsetParent, m = menu.getBoundingClientRect(), b = button.getBoundingClientRect()
  const x = b.left + b.width / 2 - m.left - menu.clientLeft
  const left = Math.max(8, Math.min(x - box.offsetWidth / 2, menu.clientWidth - box.offsetWidth - 8))
  box.style.left = left + 'px'
  box.style.top = b.bottom - m.top - menu.clientTop - 1 + 'px'
  box.style.setProperty('--tip', x - left + 'px')
}
$('colour').onclick = () => showColours($('colours').hidden)
// a click anywhere else closes the popup
window.addEventListener('pointerdown', e => { if (!e.target.closest('#colours, #colour')) showColours(false) })
$('hex').oninput = e => { if (hex(e.target.value)) pick(e.target.value) }
$('colourReset').onclick = () => pick(null)
paint()

function applyLook(m) {
  serverLook = m
  paint()
  $('panel').classList.toggle('left', m.side === 'left')
  panelKey = m.panelKey || 'Tab'
  teleport = m.teleport !== false
  for (const node of document.querySelectorAll('[data-key]')) if (m.keys && m.keys[node.dataset.key]) node.textContent = m.keys[node.dataset.key]
}

function toast(text) { handlers.toast({ text }) }
let toastTimer
const handlers = {
  panel: m => { $('panel').hidden = !m.open; if (!m.open) showColours(false); if (m.tab) tab = m.tab; if (!session) renderLists() },
  focus: m => { $('panel').classList.toggle('keyboard', !m.on); if (!m.on && document.activeElement) document.activeElement.blur() },
  config: m => { if (m.photos) { photos = m.photos; setupPhotos() }
    if (m.version) $('ver').textContent = 'v' + String(m.version).replace(/^v/, ''); applyLook(m); if (!staticDone) { messages = m.messages || {}; buildFields(); translateStatic() } types = Array.isArray(m.types) ? m.types : []; typeColours = Array.isArray(m.typeColours) && m.typeColours.length ? m.typeColours : typeColours; remember = m.remember !== false; if (remember && !looked) { loadLook(); showAction() } looked = true; renderTypes(); defaultFov = m.defaultFov; document.documentElement.style.setProperty('--scale', m.scale || 1); if (m.gameFov) $('zoom').title = t('Zoom (FOV): editor default %s, game default %s', f(m.defaultFov, 1), f(m.gameFov, 1)); if (!startIdSet) { $('startId').value = m.startId; startIdSet = true } },
  // Lua sends an empty table as [] and a missing list as nothing
  preview: m => { $('preview').value = m.text },
  data: m => { format = Object.values(m.format || {}); renderFormat(); const had = new Set(cameras.map(c => c.uid)); cameras = Object.values(m.cameras || {}); const fresh = had.size ? cameras.filter(c => !had.has(c.uid)) : []; for (const c of fresh) opened.add(c.group || ''); /* new cameras must not sit under a closed heading */
    if (fresh.length && problems) { problems = null; $('problemBar').hidden = true; send('problemsOn', { on: false }) } /* the problem filter would hide them */
    presets = m.presets || {}; learned = m.learned || {}; undo = m.undo || false; if (!session || session.preview) renderLists(); if (session) renderSession()
    const hidden = fresh.filter(c => !shown().some(x => x.uid === c.uid)).length
    if (hidden) toast(t(hidden === 1 ? '1 new camera is hidden by the filters' : '%d new cameras are hidden by the filters', hidden)) }, // the lists show during View too
  nearby: m => { nearby = Object.values(m.nearby || {}); renderNearby() },
  session: m => { session = m.session || null; renderSession() },
  shot: m => {
    // the game's full-size capture, scaled down to fit the chosen size: never cut, never enlarged
    const [width, height] = $('photoSize').value.split('x').map(Number), { format, quality } = photos
    const img = new Image()
    img.onload = () => {
      const scale = Math.min(1, width / img.width, height / img.height)
      const canvas = Object.assign(document.createElement('canvas'), { width: Math.round(img.width * scale), height: Math.round(img.height * scale) })
      canvas.getContext('2d').drawImage(img, 0, 0, canvas.width, canvas.height)
      const data = canvas.toDataURL(format, quality)
      if (m.preview) {
        $('photoImg').src = data
        $('photoMeta').textContent = canvas.width + 'x' + canvas.height + ', ' + Math.round(data.length * 0.75 / 1024) + ' KB'
        $('photoShot').hidden = false
      }
      send('shot', { uid: m.uid, data })
    }
    img.onerror = () => send('shot', { uid: m.uid, data: false })
    img.src = m.data
  },
  update: m => {
    const u = m.update, b = $('updateBadge')
    b.hidden = !u
    $('ver').hidden = !!u
    if (!u) return
    b.textContent = t('Update available')
    b.title = t('New version %s available (you have %s)', u.version, u.current)
    b.onclick = () => {
      const path = /^https:\/\/github\.com\/(.*)$/.exec(u.url)?.[1]
      if (path === undefined) return
      const url = 'https://github.com/' + path // rebuilt so only github.com can ever open
      window.invokeNative ? window.invokeNative('openUrl', url) : window.open(url, '_blank')
    }
  },
  problems: m => {
    const list = Object.values(m.list || {})
    problems = list.length ? new Map(list.map(p => [p.uid, p])) : null
    $('problemBar').hidden = !list.length
    send('problemsOn', { on: !!problems })
    $('problemText').textContent = list.length === 1 ? t('1 camera has a problem') : t('%d cameras have a problem', list.length)
    renderSaved()
  },
  export: m => { $('preview').value = m.text; $('preview').scrollTop = 0 },
  toast: m => {
    $('toast').textContent = m.text
    clearTimeout(toastTimer)
    toastTimer = setTimeout(() => { $('toast').textContent = '' }, 3000)
  },
}
const byType = new Map(Object.entries(handlers))
window.addEventListener('message', e => {
  const handle = byType.get(e.data.type)
  if (typeof handle === 'function') handle(e.data)
})
renderLists()
