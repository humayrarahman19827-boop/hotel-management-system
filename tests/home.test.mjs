import { test } from 'node:test'
import assert from 'node:assert/strict'
import { chromium } from '@playwright/test'

test('homepage navigation, mobile menu, dates and disclosures', async () => {
  const browser = await chromium.launch({ channel: process.env.PLAYWRIGHT_CHANNEL || 'msedge' })
  try {
    const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, reducedMotion: 'reduce' })
    const errors = []
    page.on('pageerror', error => errors.push(error.message))
    await page.goto(process.env.REDMERE_TEST_URL || 'http://127.0.0.1:5173/')
    await page.getByRole('heading', { name: 'Find a Stay that Feels Like Your Destination' }).waitFor()
    for (const width of [1440, 1920, 2560]) {
      await page.setViewportSize({ width, height: 1000 })
      const frame = await page.locator('.landing-site').boundingBox()
      const photo = await page.locator('.landing-hero-photo').boundingBox()
      assert.deepEqual([frame.x, frame.y, frame.width], [0, 0, width])
      assert.deepEqual([photo.x, photo.width], [0, width])
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), width)
    }
    await page.locator('.spot-grid .spot').last().waitFor()
    assert.ok(await page.locator('.spot-grid .spot').count() >= 3)
    const typography = await page.locator('.landing-intro h1 > span').evaluate(async heading => {
      await document.fonts.ready
      return [getComputedStyle(heading).fontFamily, document.fonts.check('400 50px "Instrument Serif"')]
    })
    assert.match(typography[0], /Instrument Serif/)
    assert.equal(typography[1], true)
    await page.getByRole('button', { name: 'Next experience' }).click()
    assert.equal(await page.locator('.ap-card[data-o="0"] h3').textContent(), 'Curated With Care')
    await page.getByRole('button', { name: 'Exceptional Hotel Booking' }).click()
    await page.getByText('Book handpicked hotels', { exact: false }).waitFor({ state: 'visible' })
    await page.getByText('Can I book more than one room?', { exact: true }).click()
    assert.equal(await page.getByText('Yes. Select the rooms', { exact: false }).isVisible(), true)
    const arrival = new Date()
    arrival.setDate(arrival.getDate() + 10)
    const departure = new Date(arrival)
    departure.setDate(departure.getDate() + 2)
    const day = date => date.toLocaleDateString('sv-SE')
    await page.locator('select[name=location]').selectOption('sylhet')
    await page.locator('input[name=from]').fill(day(arrival))
    await page.locator('input[name=to]').fill(day(departure))
    await page.getByRole('button', { name: 'Search Hotel' }).click()
    await page.waitForURL('**/stays?**')
    assert.equal(new URL(page.url()).searchParams.get('location'), 'sylhet')
    await page.getByRole('heading', { name: 'Find your stay' }).waitFor()

    for (const width of [390, 320]) {
      await page.setViewportSize({ width, height: 844 })
      await page.goto(new URL('/', page.url()).href)
      await page.getByRole('button', { name: 'Open menu' }).click()
      assert.equal(await page.getByRole('navigation', { name: 'Main navigation' }).isVisible(), true)
      await page.keyboard.press('Escape')
      assert.equal(await page.getByRole('navigation', { name: 'Main navigation' }).isVisible(), false)
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), width)
    }
    assert.deepEqual(errors, [])
  } finally {
    await browser.close()
  }
})