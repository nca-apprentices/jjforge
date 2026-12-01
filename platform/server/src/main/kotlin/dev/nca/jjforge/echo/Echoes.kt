package dev.nca.jjforge.echo

/** Passes a message through vcs, so one request exercises REST and gRPC. */
fun interface Echoes {
    /** What vcs answers for [message]. A vcs that fails throws. */
    fun echo(message: String): String
}
