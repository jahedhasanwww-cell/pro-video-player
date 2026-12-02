package com.example.provideoplayer.update

object UpdateConfig {
    const val GITHUB_OWNER = "jahedhasanwww-cell"
    const val GITHUB_REPO = "pro-video-player"

    val LATEST_RELEASE_API_URL: String
        get() = "https://api.github.com/repos/$GITHUB_OWNER/$GITHUB_REPO/releases/latest"

    val RELEASES_PAGE_URL: String
        get() = "https://github.com/$GITHUB_OWNER/$GITHUB_REPO/releases"
}
