# Maintainer: you <you@example.com>
pkgname=rickroll-popup
pkgver=1.0.0
pkgrel=2
pkgdesc="Randomly pops up a Rick Astley video with a close button that dodges your cursor"
arch=('any')
license=('MIT')
depends=('python' 'tk' 'mpv' 'yt-dlp')
# No compiled binaries here (just a python script + text files), so skip
# debug-package generation, which otherwise requires the debugedit tool.
options=('!debug')
install="$pkgname.install"
source=("rickroll-popup.py" "rickroll-popup.service" "config.ini.example")
sha256sums=('SKIP' 'SKIP' 'SKIP')

package() {
  install -Dm755 "$srcdir/rickroll-popup.py" "$pkgdir/usr/bin/rickroll-popup"
  install -Dm644 "$srcdir/rickroll-popup.service" "$pkgdir/usr/lib/systemd/user/rickroll-popup.service"
  install -Dm644 "$srcdir/config.ini.example" "$pkgdir/usr/share/rickroll-popup/config.ini.example"
}
