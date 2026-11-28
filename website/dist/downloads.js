async function refreshDownloadCount() {
  const count = document.getElementById('download-count');
  const date = document.getElementById('download-count-date');
  const endpoint = new URL('https://api.github.com/repos/tonyjianchina/ShelterBar/releases');
  const pageSize = 100;
  const signal = AbortSignal.timeout(7000);
  endpoint.searchParams.set('per_page', pageSize);

  let total = 0;
  for (let page = 1; ; page++) {
    endpoint.searchParams.set('page', page);
    const response = await fetch(endpoint, { signal, credentials: 'omit', referrerPolicy: 'no-referrer' });
    if (!response.ok) return;

    const releases = await response.json();
    if (!Array.isArray(releases)) return;
    for (const release of releases) {
      if (release.draft) continue;
      for (const asset of release.assets) {
        if (!/^ShelterBar-.*\.(dmg|zip)$/i.test(asset.name)) continue;
        if (!Number.isSafeInteger(asset.download_count) || asset.download_count < 0) return;
        total += asset.download_count;
      }
    }
    if (releases.length < pageSize) break;
  }

  if (total === 0) return;
  const today = new Intl.DateTimeFormat('sv-SE', { timeZone: 'Asia/Shanghai' }).format(new Date());
  count.textContent = total.toLocaleString('zh-CN');
  date.dateTime = today;
  date.textContent = today.replaceAll('-', '/');
}

// Keep the dated count in the page if GitHub is unreachable or rate-limited.
refreshDownloadCount().catch(() => {});
