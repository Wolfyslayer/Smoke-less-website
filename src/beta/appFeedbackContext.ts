const key = 'smoke-less-app-feedback'
const prefix = '#app-feedback='
let currentInfo = ''

function validInfo(value: string) {
  return value.length <= 240 && !/[\u0000-\u001f\u007f]/.test(value)
}

export function captureAppFeedbackContext() {
  const { pathname, search, hash } = window.location
  if (!hash.startsWith(prefix)) return
  window.history.replaceState(window.history.state, '', pathname + search)
  try {
    const value = decodeURIComponent(hash.slice(prefix.length))
    currentInfo = validInfo(value) ? value : ''
  } catch {
    currentInfo = ''
  }
  try {
    window.sessionStorage.setItem(key, currentInfo)
  } catch {
    // The form can use the in-memory context when tab storage is unavailable.
  }
}

export function getAppFeedbackContext() {
  try {
    const value = window.sessionStorage.getItem(key) ?? currentInfo
    return validInfo(value) ? value : ''
  } catch {
    return currentInfo
  }
}

export function clearAppFeedbackContext() {
  currentInfo = ''
  try {
    window.sessionStorage.removeItem(key)
  } catch {
    // Current tab memory has already been cleared.
  }
}
