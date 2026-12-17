class Cassetto < Formula
  desc "Local PDF and developer tools as a Mac app, CLI, and MCP server"
  homepage "https://github.com/Pitusaa/Cassetto"
  url "https://github.com/Pitusaa/Cassetto/archive/refs/tags/v0.1.0.tar.gz"
  sha256 "0ae94984cd7f7b084cf8def5dffaa56e755dd10f35eff72e337ba3d38dde9c03"
  license "MIT"
  head "https://github.com/Pitusaa/Cassetto.git", branch: "main"

  depends_on xcode: ["16.0", :build]
  depends_on macos: :sequoia

  def install
    # Homebrew already runs the build in its own sandbox.
    ENV["CASSETTO_BUILD_FLAGS"] = "--disable-sandbox"
    system "./scripts/build-app.sh"
    prefix.install "dist/Cassetto.app"
    bin.install_symlink prefix/"Cassetto.app/Contents/MacOS/cassetto"
  end

  def caveats
    <<~EOS
      To add the app to your Applications folder:
        ln -sfn #{opt_prefix}/Cassetto.app /Applications/Cassetto.app
    EOS
  end

  test do
    assert_match "dev.json", shell_output("#{bin}/cassetto list")
  end
end
