class Cassetto < Formula
  desc "Local PDF and developer tools as a Mac app, CLI, and MCP server"
  homepage "https://github.com/Pitusaa/Cassetto"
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
