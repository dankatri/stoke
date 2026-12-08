cask "stoke-usb" do
  version "0.1.0"
  sha256 "e711a0c953fc378d04b9b841cff21d36e46706f56e18baddbfdb370a7b6cabb3"

  url "https://github.com/dankatri/stoke/releases/download/v#{version}/Stoke-USB-#{version}-arm64.dmg"
  name "Stoke USB"
  desc "Native Apple Silicon macOS USB file manager for MTP Kindle devices"
  homepage "https://github.com/dankatri/stoke"

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64

  app "Stoke USB.app"

  zap trash: [
    "~/Library/Containers/dev.stokeusb.app",
    "~/Library/Preferences/dev.stokeusb.app.plist",
  ]
end
