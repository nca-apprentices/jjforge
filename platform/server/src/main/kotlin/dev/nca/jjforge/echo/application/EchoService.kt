package dev.nca.jjforge.echo.application

import dev.nca.jjforge.echo.Echoes
import dev.nca.jjforge.echo.client.VcsClient
import org.springframework.stereotype.Service

/** Implements [Echoes] with the gRPC client of vcs. */
@Service
class EchoService(
    private val vcs: VcsClient,
) : Echoes {
    override fun echo(message: String): String = vcs.echo(message)
}
