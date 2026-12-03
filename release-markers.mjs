const PREFIX = 'refs/tags/pre-release/'

export function prereleaseRef(tag) {
  const match = /^ai-scan-[0-9a-f]{12}-(\d{4})(\d\d)(\d\d)-(\d\d)(\d\d)(\d\d)$/.exec(tag)
  if (!match) throw new Error(`Invalid AI Scan candidate tag: ${tag}`)
  const [, year, month, day, hour, minute, second] = match
  const timestamp = `${year}-${month}-${day}T${hour}:${minute}:${second}.000Z`
  const date = new Date(timestamp)
  if (!Number.isFinite(date.getTime()) || date.toISOString() !== timestamp) {
    throw new Error(`Invalid AI Scan candidate timestamp: ${tag}`)
  }
  return `${PREFIX}${tag}`
}

export function parsePrereleaseRefs(output) {
  if (output === '' || output === '\n') return []
  return output
    .replace(/\n$/, '')
    .split('\n')
    .map((line) => {
      const match = /^([0-9a-f]{40}|[0-9a-f]{64})\t(refs\/tags\/pre-release\/(.+))$/.exec(line)
      if (!match || /^0+$/.test(match[1])) throw new Error('Invalid AI Scan candidate ref')
      const [, oid, ref, tag] = match
      prereleaseRef(tag) // Validate the candidate tag and timestamp.
      return { oid, ref, tag }
    })
}
