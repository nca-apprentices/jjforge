package dev.nca.jjforge.identity.application

import com.fasterxml.jackson.module.kotlin.convertValue
import com.fasterxml.jackson.module.kotlin.jacksonObjectMapper
import org.springframework.boot.ApplicationArguments
import org.springframework.boot.ApplicationRunner
import org.springframework.context.annotation.Profile
import org.springframework.core.annotation.Order
import org.springframework.jdbc.core.simple.JdbcClient
import org.springframework.stereotype.Component
import org.springframework.transaction.annotation.Transactional
import org.yaml.snakeyaml.Yaml
import java.nio.file.Files
import java.nio.file.Path
import java.util.UUID

/**
 * Loads the organizations, people, and identities of the seed file into the
 * schema `identity`, so the local stack has people to sign in. It runs before
 * Migration closes the context. A second run adds what is missing and
 * changes nothing else.
 */
@Component
@Profile("seed")
@Order(0)
class Seed(
    private val jdbc: JdbcClient,
    private val properties: SeedProperties,
) : ApplicationRunner {
    @Transactional
    override fun run(args: ApplicationArguments) {
        val file = read(Path.of(properties.file))
        val orgs = file.orgs.associateWith { org(it) }
        for (person in file.principals) {
            val principal = principal(person.name)
            for ((org, role) in person.roles) {
                member(orgs.getValue(org), principal, role)
            }
            for (account in person.identities) {
                identity(account, principal)
            }
        }
    }

    private fun read(path: Path): SeedFile =
        Files.newBufferedReader(path).use { reader ->
            jacksonObjectMapper().convertValue(Yaml().load<Map<String, Any>>(reader))
        }

    private fun org(name: String): UUID {
        jdbc
            .sql("INSERT INTO identity.org (id, name) VALUES (?, ?) ON CONFLICT (name) DO NOTHING")
            .params(UUID.randomUUID(), name)
            .update()
        return jdbc
            .sql("SELECT id FROM identity.org WHERE name = ?")
            .param(name)
            .query(UUID::class.java)
            .single()
    }

    private fun principal(name: String): UUID {
        jdbc
            .sql(
                "INSERT INTO identity.principal (id, kind, name) VALUES (?, 'human', ?) " +
                    "ON CONFLICT (name) DO NOTHING",
            ).params(UUID.randomUUID(), name)
            .update()
        return jdbc
            .sql("SELECT id FROM identity.principal WHERE name = ?")
            .param(name)
            .query(UUID::class.java)
            .single()
    }

    private fun member(
        org: UUID,
        principal: UUID,
        role: String,
    ) {
        jdbc
            .sql(
                "INSERT INTO identity.member (org_id, principal_id, role) VALUES (?, ?, ?) " +
                    "ON CONFLICT (org_id, principal_id) DO UPDATE SET role = excluded.role",
            ).params(org, principal, role)
            .update()
    }

    private fun identity(
        identity: SeedIdentity,
        principal: UUID,
    ) {
        jdbc
            .sql(
                "INSERT INTO identity.identity (issuer, subject, principal_id) VALUES (?, ?, ?) " +
                    "ON CONFLICT (issuer, subject) DO NOTHING",
            ).params(identity.issuer, identity.subject, principal)
            .update()
    }
}

/** The seed file, as `deploy/twins/seed.yaml` writes it. */
data class SeedFile(
    val orgs: List<String>,
    val principals: List<SeedPrincipal>,
)

/** A person, with their role in each organization and their identities. */
data class SeedPrincipal(
    val name: String,
    val roles: Map<String, String> = emptyMap(),
    val identities: List<SeedIdentity> = emptyList(),
)

/** An account at a provider, as the `iss` and `sub` of its ID tokens name it. */
data class SeedIdentity(
    val issuer: String,
    val subject: String,
)
