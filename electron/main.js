// Kiosk shell for the departures board: serves the CRA build/ folder on a local port and shows
// it fullscreen. Replaces the old "serve -s build" + Chrome fullscreen pair. The flights API
// (interimaginary-departures-api) still runs separately; its URL is baked in at build time
// via REACT_APP_SERVER_API_URL.
const {
    app,
    BrowserWindow,
    Menu,
    powerSaveBlocker,
    screen,
} = require('electron')
const http = require('http')
const fs = require('fs')
const path = require('path')

const DEV = process.argv.includes('--dev')
const BUILD_DIR = path.join(__dirname, '..', 'build')
const INDEX = path.join(BUILD_DIR, 'index.html')
// How long after a display change or loss of focus to pull the window back to the front.
// Raise it if the Start screen still wins after a monitor is reconnected.
const REFOCUS_DELAY_MS = 1500

const TYPES = {
    '.html': 'text/html',
    '.js': 'text/javascript',
    '.css': 'text/css',
    '.json': 'application/json',
    '.png': 'image/png',
    '.jpg': 'image/jpeg',
    '.svg': 'image/svg+xml',
    '.ico': 'image/x-icon',
    '.mp3': 'audio/mpeg',
    '.otf': 'font/otf',
    '.ttf': 'font/ttf',
    '.woff': 'font/woff',
    '.woff2': 'font/woff2',
}

// Maps a request path to a file in build/. Anything that isn't a real file (including paths
// that try to climb out of build/) gets index.html.
function resolveFile(urlPath) {
    const file = path.join(BUILD_DIR, decodeURIComponent(urlPath.split('?')[0]))
    const inside = file.startsWith(BUILD_DIR + path.sep)
    return inside && fs.existsSync(file) && fs.statSync(file).isFile()
        ? file
        : INDEX
}

function serveBuild() {
    const server = http.createServer((req, res) => {
        const file = resolveFile(req.url)
        res.setHeader(
            'Content-Type',
            TYPES[path.extname(file)] || 'application/octet-stream'
        )
        fs.createReadStream(file).pipe(res)
    })
    // Port 0 = any free port, so it can't clash with a dev server or a leftover "serve" task.
    return new Promise((resolve) =>
        server.listen(0, '127.0.0.1', () => resolve(server.address().port))
    )
}

if (require.main === module && !process.versions.electron) {
    // `node electron/main.js`: self-check of the path mapping (needs `yarn build` first).
    const assert = require('assert')
    assert.strictEqual(resolveFile('/'), INDEX)
    assert.strictEqual(
        resolveFile('/nope'),
        INDEX,
        'unknown paths fall back to index.html'
    )
    assert.strictEqual(
        resolveFile('/../package.json'),
        INDEX,
        'cannot read outside build/'
    )
    assert.strictEqual(
        resolveFile('/favicon.ico?v=1'),
        path.join(BUILD_DIR, 'favicon.ico')
    )
    console.log('ok')
} else {
    // Same switch the Chrome fullscreen task used, so flight announcements play unattended.
    app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required')
    app.commandLine.appendSwitch('disable-pinch')

    app.whenReady().then(async () => {
        if (!fs.existsSync(INDEX)) {
            console.error(`No UI build at ${INDEX}. Run "yarn build" first.`)
            app.exit(1)
            return
        }
        const port = await serveBuild()
        // No menu means none of its shortcuts: Ctrl+W would close the board (and Windows does not
        // relaunch it), Ctrl+Shift+I would open DevTools. Staff exit is Ctrl+Alt+Del, sign out.
        if (!DEV) Menu.setApplicationMenu(null)
        const win = new BrowserWindow({
            kiosk: !DEV,
            frame: DEV,
            alwaysOnTop: !DEV,
            autoHideMenuBar: true,
            backgroundColor: '#000000',
        })
        win.loadURL(`http://127.0.0.1:${port}/`)

        if (!DEV) {
            // Windows 10's full-screen Start takes the foreground when the monitor is unplugged and
            // plugged back in (and alwaysOnTop does not keep us above it). Nothing else should ever be
            // in front on the kiosk, so take the foreground back after a display change or a loss of focus.
            let refocusTimer
            let quitting = false
            const bringToFront = () => {
                if (quitting || win.isDestroyed()) return
                if (win.isMinimized()) win.restore()
                win.setKiosk(true)
                win.show()
                win.moveTop()
                win.focus()
                // Windows can refuse the foreground (or the monitor may still be unplugged): keep trying.
                if (!win.isFocused()) bringToFrontSoon()
            }
            // Windows keeps rearranging windows for a moment after a display change, so wait it out.
            // One reconnect fires a burst of events; only the last one schedules a raise.
            const bringToFrontSoon = () => {
                clearTimeout(refocusTimer)
                refocusTimer = setTimeout(bringToFront, REFOCUS_DELAY_MS)
            }
            app.on('before-quit', () => {
                quitting = true
                clearTimeout(refocusTimer)
            })
            for (const event of [
                'display-added',
                'display-removed',
                'display-metrics-changed',
            ]) {
                screen.on(event, bringToFrontSoon)
            }
            win.on('blur', bringToFrontSoon)
        }

        // Unattended: keep the display on, and reload instead of leaving a dead screen.
        powerSaveBlocker.start('prevent-display-sleep')
        win.webContents.on('render-process-gone', (_e, details) => {
            console.error(`Renderer gone (${details.reason}), reloading`)
            win.reload()
        })
    })

    app.on('window-all-closed', () => app.quit())
}
