// node walk.mjs [en|hi] [width height] : does each main task in the built website on a small phone,
// by the names on the buttons, and saves a screenshot of every step into shots/.
import http from 'node:http'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { createRequire } from 'node:module'

const here = path.dirname(fileURLToPath(import.meta.url))
const require = createRequire(process.env.PLAYWRIGHT_FROM ?? path.join(here, '../../../Tyre It User Application/app/package.json'))
const { chromium } = require('playwright')
const lang = process.argv[2] ?? 'en', W = +(process.argv[3] ?? 360), H = +(process.argv[4] ?? 740)
const root = path.join(here, '../build/web'), out = path.join(here, 'shots', `${lang}-${W}`)
fs.rmSync(out, { recursive: true, force: true }); fs.mkdirSync(out, { recursive: true })
const hi = Object.fromEntries([...fs.readFileSync(path.join(here, '../lib/data/hi.dart'), 'utf8').matchAll(/^\s*(['"])(.+?)\1: '(.*)',$/gm)].map(m => [m[2], m[3]]))
const t = s => (lang === 'hi' ? hi[s] ?? s : s)

const types = { '.js': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.html': 'text/html', '.png': 'image/png', '.webp': 'image/webp', '.wav': 'audio/wav', '.ttf': 'font/ttf', '.otf': 'font/otf' }
const server = http.createServer((q, r) => {
  let f = path.join(root, decodeURIComponent(q.url.split('?')[0]))
  if (!f.startsWith(root) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) f = path.join(root, 'index.html')
  r.writeHead(200, { 'content-type': types[path.extname(f)] ?? 'application/octet-stream' }); fs.createReadStream(f).pipe(r)
}).listen(0)
const url = `http://127.0.0.1:${server.address().port}/`
const browser = await chromium.launch({ channel: 'chrome' })
const page = await browser.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: +(process.env.SCALE || 1) })
const errors = []
page.on('pageerror', e => errors.push(e.message))
page.on('console', m => m.type() === 'error' && errors.push(m.text()))
// What the next file dialog answers with: a photo, or the JPEG a signature has to be.
let picked = ['photo.webp', 'image/webp', '../assets/img/fitter-thumb.webp']
page.on('filechooser', c => c.setFiles({ name: picked[0], mimeType: picked[1], buffer: fs.readFileSync(path.join(here, picked[2])) }))

const boxes = name => page.evaluate(name => [...document.querySelectorAll('flt-semantics, flt-semantics input, textarea')]
  .map(e => ({ e, label: (e.getAttribute('aria-label') ?? (e.children.length && e.querySelector('flt-semantics') ? '' : e.textContent) ?? '').trim() }))
  .filter(x => x.label === name || x.label.startsWith(name + '\n'))
  .map(x => x.e.getBoundingClientRect()).filter(r => r.width && r.height).map(r => ({ x: r.x + r.width / 2, y: r.y + r.height / 2 })), name)

async function tap(name, { last = false, optional = false, under = false } = {}) {
  const label = t(name)
  for (let i = 0; i < (optional ? 3 : 40); i++) {
    const found = await boxes(label)
    const b = last ? found.at(-1) : found[0]
    // `under`: something far down a page, which must be scrolled clear of the bottom bar first.
    const low = under ? H - 100 : H
    if (b && b.y > 0 && b.y < low) { await page.mouse.click(b.x, b.y); await page.waitForTimeout(900); return }
    if (i > 6) { await page.mouse.move(W / 2, H / 2); await page.mouse.wheel(0, b && b.y < 0 ? -200 : 200) }
    await page.waitForTimeout(250)
  }
  if (optional) return
  await page.screenshot({ path: path.join(out, 'fail.png') })
  const seen = await page.evaluate(() => [...document.querySelectorAll('flt-semantics')].map(e => e.getAttribute('aria-label') ?? (e.querySelector('flt-semantics') ? '' : e.textContent)).filter(Boolean))
  throw new Error(`cannot find "${label}". On screen: ${seen.join(' | ')}`)
}
let n = 0
const shot = async name => { await page.waitForTimeout(500); await page.screenshot({ path: path.join(out, `${String(++n).padStart(2, '0')}-${name}.png`) }) }
const code = async digits => { for (const d of digits) await tap(d) }
// Clicks into a text field by its label and types.
async function type(label, text) {
  const box = page.getByRole('textbox', { name: t(label) }).first()
  await box.click(); await page.waitForTimeout(400); await page.keyboard.type(text, { delay: 30 }); await page.waitForTimeout(600)
}
const help = async button => {
  // A press made while a page is still sliding in is lost, so look that Help really opened.
  for (let i = 0; i < 3 && !(await boxes(t('Call Tyre It'))).length; i++) { await page.waitForTimeout(700); await tap('Help', { optional: true }) }
  await tap(button, { under: true }); await page.waitForTimeout(600)
}

try {
  await page.goto(url + '?sem=1'); await page.waitForTimeout(3500)
  // Play Store screenshots only: SCALE=3 STORE=1 node walk.mjs en 360 720
  if (process.env.STORE) {
    const keep = async name => { await page.waitForTimeout(4500); await page.screenshot({ path: path.join(here, '../../design/store', `screen-${name}.png`) }) }
    await tap(lang === 'hi' ? 'हिंदी' : 'English'); await tap('Use the sample number'); await tap('Send code'); await tap('Use the sample number'); await tap('Sign in'); await keep('1-new-order')
    await tap(t('Yes, I have all {n}. Accept').replace('{n}', '4')); await tap('Today'); await keep('2-today')
    await tap('Stock'); await keep('3-stock')
    await tap('Sold at the counter'); await type('Search size or name', '185/65'); await tap('CEAT Milaze X3 185/65 R15'); await keep('4-counter-sale'); await tap('Back')
    await tap('Money'); await keep('5-money')
    // Far down Today: a tall window for a moment, so nothing has to be scrolled to.
    await tap('Today'); await page.setViewportSize({ width: W, height: 3000 }); await page.waitForTimeout(1500)
    await page.mouse.click(...await boxes(t('My shop’s numbers')).then(b => [b[0].x, b[0].y])); await page.setViewportSize({ width: W, height: H }); await keep('6-numbers')
    await browser.close(); server.close(); process.exit(0)
  }
  await shot('language'); await tap(lang === 'hi' ? 'हिंदी' : 'English')
  await shot('login'); await tap('Use the sample number'); await tap('Send code'); await tap('Use the sample number'); await tap('Sign in')
  await page.waitForTimeout(800); await shot('new-order')
  await tap(t('Yes, I have all {n}. Accept').replace('{n}', '4')); await shot('accepted')
  await tap('Add your bill'); await shot('bill'); await type('Bill number', 'B-104'); await tap('Choose a PDF or photo'); await shot('bill-picked'); await tap('Send this bill'); await shot('bill-sent')
  await tap('Packed? Take a photo'); await shot('pack'); await tap('Take photo'); await page.waitForTimeout(1200); await shot('pack-photo'); await tap('Tyres are ready'); await shot('ready')
  await tap('Give tyres — enter code'); await shot('code'); await code('7314'); await shot('handed-over')
  await tap('Today'); await shot('today'); await page.mouse.move(W / 2, H / 2); await page.mouse.wheel(0, 2000); await shot('today-end')
  // Closing and reopening, the hours page, and the car booked for fitting.
  await page.mouse.wheel(0, -4000); await page.waitForTimeout(600)
  await tap('Close'); await shot('close-shop'); await tap('For 1 hour'); await shot('closed'); await tap('Open now'); await shot('open-again')
  await tap('Close'); await tap('Holiday or weekly off'); await shot('hours'); await tap('Back'); await page.waitForTimeout(600)
  await tap('Vehicle has arrived', { under: true }); await shot('arrived'); await tap('Start work', { under: true }); await tap('Check the fit', { under: true }); await shot('fit-check'); await tap('All checked'); await tap('Work done — enter code', { under: true }); await page.keyboard.type('3690', { delay: 60 }); await shot('job-code'); await tap('Finish the job'); await shot('job-done')
  // The app's own GST bill: set up once, then one tap on the order.
  await tap('Help'); await tap('Your GST bill', { under: true }); await page.waitForTimeout(600); await shot('bill-setup')
  await type('Letters for your bill numbers, like GT', 'GT'); picked = ['sign.jpg', 'image/jpeg', '../test/fixtures/signature.jpg']
  await tap('Take a photo', { under: true }); await page.waitForTimeout(1500); await shot('bill-signed'); await tap('Save'); await shot('bill-saved'); await tap('Back')
  await tap('Today'); await page.mouse.move(W / 2, H / 2); await page.mouse.wheel(0, -4000); await page.waitForTimeout(600); await tap('Add your bill', { under: true }); await shot('bill-preview'); await tap('Make the bill', { under: true }); await shot('bill-made'); await tap('Done', { under: true })
  await tap('Orders'); await shot('orders'); await tap('Finished'); await shot('finished')
  await tap('Stock'); await shot('stock'); await tap(`${t('Check stock')} (5)`); await shot('check')
  await tap('Back'); await tap('Update many'); await shot('bulk'); await tap('Back')
  await tap('Add a tyre to my list', { under: true }); await shot('add'); await tap('CEAT SecuraDrive 205/55 R16'); await type('Your price for each (₹)', '5800'); await shot('add-price'); await tap('Send to Tyre It'); await shot('add-sent'); await tap('Back')
  // A sale at the counter: search, tap the tyre, Sold.
  await tap('Stock'); await page.mouse.move(W / 2, H / 2); await page.mouse.wheel(0, -6000); await page.waitForTimeout(600)
  await tap('Sold at the counter'); await shot('sell'); await type('Search size or name', '185/65'); await tap('CEAT Milaze X3 185/65 R15'); await shot('sell-picked'); await tap('Sold 1 tyre'); await page.waitForTimeout(900); await shot('sold'); await tap('Undo', { under: true }); await shot('sale-undone'); await tap('Back')
  await tap('Money'); await shot('money'); await tap(t('Order {id}').replace('{id}', 'TI-2030')); await shot('payment'); await tap('Close', { optional: true }); await tap('Bills'); await shot('bills')
  await tap('Help'); await shot('help'); await page.mouse.move(W / 2, H / 2); await page.mouse.wheel(0, 2000); await shot('help-end')
  await help('A new order comes'); await shot('second-order')
  await tap('I cannot take this'); await shot('why-not'); await tap('I do not have this tyre'); await shot('after-no')
  // Only some of them in the shop.
  await help('A new order comes'); await tap('I cannot take this'); await tap('I have only some'); await shot('only-some'); await tap(t('Accept {n} of {total}').replace('{n}', '3').replace('{total}', '4')); await shot('part-accepted')
  await help('A customer asks if you have a tyre'); await shot('stock-question'); await tap(t('Yes, I have all {n}. Accept').replace('{n}', '4')); await shot('held')
  await help('A customer changes an order'); await shot('changed'); await tap('OK, I have seen this')
  await help('A customer cancels an order'); await shot('cancelled'); await tap('OK, I will not send it')
  await help('A replacement is approved'); await shot('return'); await tap('OK, I have seen this')
  await tap('Today'); await tap('Take back the old tyre', { under: true }); await shot('take-back'); await tap('Damaged', { under: true }); await tap('I have the old tyre', { under: true }); await shot('taken-back')
  // The owner adds a helper, who then signs in and sees no money.
  await tap('Help'); await tap('My helpers', { under: true }); await type('Name', 'Ramesh'); await type('Mobile number', '9123456780'); await shot('helper-add'); await tap('Add', { under: true }); await page.waitForTimeout(900); await shot('helpers'); await tap('Back')
  await page.mouse.move(W / 2, H / 2); await tap('Log out', { under: true }); await tap('Yes, log out'); await page.waitForTimeout(900)
  await type('Mobile number', '9123456780'); await tap('Send code'); await tap('Use the sample number'); await tap('Sign in'); await page.waitForTimeout(1200); await tap('Stop ringing, look later', { optional: true }); await shot('helper-today'); await tap('Stock'); await shot('helper-stock'); await tap('Help'); await shot('helper-help')
  await tap('Log out', { under: true }); await tap('Yes, log out'); await page.waitForTimeout(900); await tap('Use the sample number'); await tap('Send code'); await tap('Use the sample number'); await tap('Sign in'); await page.waitForTimeout(1200)
  // Numbers, a warranty claim and WhatsApp alerts.
  await tap('Today'); await tap('My shop’s numbers', { under: true }); await shot('numbers'); await tap('Back')
  await tap('Warranty claim', { under: true }); await shot('claims'); await tap('New claim'); picked = ['photo.jpg', 'image/jpeg', '../test/fixtures/signature.jpg']
  await tap('Take a photo'); await page.waitForTimeout(900); await type('Which tyre (name and size)', 'CEAT Milaze X3 185/65 R15'); await shot('claim-new')
  await page.mouse.move(W / 2, H / 2); await page.mouse.wheel(0, 250); await page.waitForTimeout(600); await tap('Bulge', { under: true }); await shot('claim-damage'); await tap('Send claim'); await page.waitForTimeout(900); await shot('claim-sent'); await tap('Back')
  await tap('Help'); await tap('WhatsApp alerts', { under: true }); await type('WhatsApp number', '9812345678'); await tap('Send a test message'); await page.waitForTimeout(600); await shot('whatsapp'); await tap('Back'); await tap('Back', { optional: true }); await tap('Today')
  await help('Pretend there is no internet'); await tap('Back', { optional: true }); await tap('Stock'); await shot('offline')
} finally {
  if (errors.length) console.log('errors:', [...new Set(errors)].slice(0, 8))
  console.log('screenshots in', out, n)
  await browser.close(); server.close()
}
