#!/usr/bin/env node
/**
 * Add or remove bundle names in a DSH profile's `dsh.profile.bundles` list.
 *
 * The list is what decides which bundles a profile boots. `dsh plugin add`
 * installs a package into `profiles/<name>/node_modules`, but it does not add
 * the name to that list, so the bundle would stay inactive. This script does
 * exactly that one edit, idempotently, with a single rolling backup:
 *
 *   node scripts/register-bundles.mjs <profileDir> add    <pkg>...
 *   node scripts/register-bundles.mjs <profileDir> remove <pkg>...
 *   node scripts/register-bundles.mjs <profileDir> list
 *   node scripts/register-bundles.mjs <profileDir> add <pkg> --dry-run
 *
 * A profile whose `package.json` is missing is created with an empty bundle
 * list, because that is what a freshly initialised profile holds. Nothing else
 * in the file is rewritten: key order and unrelated fields are preserved.
 */
import { existsSync } from 'node:fs'
import { readFile, writeFile, copyFile, mkdir } from 'node:fs/promises'
import { join, resolve } from 'node:path'

const USAGE = `usage: node scripts/register-bundles.mjs <profileDir> add|remove|list [pkg...] [--dry-run]`

function fail(message) {
  console.error(message)
  console.error(USAGE)
  process.exit(2)
}

const args = process.argv.slice(2).filter((arg) => arg !== '--dry-run')
const dryRun = process.argv.includes('--dry-run')
const [profileDir, action, ...packages] = args

if (!profileDir || !action) fail('missing arguments')
if (!['add', 'remove', 'list'].includes(action)) fail(`unknown action: ${action}`)
if (action !== 'list' && packages.length === 0) fail('no package name given')

const dir = resolve(profileDir)
const file = join(dir, 'package.json')

if (!existsSync(dir)) await mkdir(dir, { recursive: true })

let profile
let created = false
if (existsSync(file)) {
  try {
    profile = JSON.parse(await readFile(file, 'utf8'))
  } catch (error) {
    fail(`${file} is not valid JSON: ${error.message}`)
  }
} else {
  profile = { name: 'dsh-profile-custom', private: true }
  created = true
}

if (action === 'list') {
  const bundles = profile?.dsh?.profile?.bundles ?? []
  if (bundles.length === 0) console.log('(no bundles)')
  else for (const bundle of bundles) console.log(bundle)
  process.exit(0)
}

profile.dsh ??= {}
profile.dsh.profile ??= {}
const bundles = profile.dsh.profile.bundles ?? (profile.dsh.profile.bundles = [])

let changed = 0
if (action === 'add') {
  for (const name of packages) {
    if (bundles.includes(name)) {
      console.log(`= ${name} already registered`)
      continue
    }
    bundles.push(name)
    changed += 1
    console.log(`+ ${name} registered`)
  }
} else {
  for (const name of packages) {
    const index = bundles.indexOf(name)
    if (index === -1) {
      console.log(`= ${name} was not registered`)
      continue
    }
    bundles.splice(index, 1)
    changed += 1
    console.log(`- ${name} unregistered`)
  }
}

if (changed === 0 && !created) {
  console.log('nothing to write')
  process.exit(0)
}

const next = `${JSON.stringify(profile, null, 2)}\n`
if (dryRun) {
  console.log(`--dry-run: would write ${file}`)
  console.log(next)
  process.exit(0)
}

if (existsSync(file)) await copyFile(file, `${file}.bak`)
await writeFile(file, next)
console.log(`wrote ${file}${created ? ' (created)' : ''} — bundles: ${bundles.join(', ') || '(none)'}`)
