package com.coveplayer.app

internal object CoveNetworkPolicy {
    const val USER_AGENT = "CovePlayer/0.1"

    fun withUserAgent(headers: Map<String, String>): Map<String, String> {
        val result = LinkedHashMap<String, String>(headers.size + 1)
        headers.forEach { (name, value) ->
            if (!name.equals("User-Agent", ignoreCase = true)) {
                result[name] = value
            }
        }
        result["User-Agent"] = USER_AGENT
        return result
    }
}
