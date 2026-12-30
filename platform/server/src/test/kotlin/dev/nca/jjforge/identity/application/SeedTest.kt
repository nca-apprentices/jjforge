package dev.nca.jjforge.identity.application

import dev.nca.jjforge.TestcontainersConfiguration
import org.junit.jupiter.api.Test
import org.springframework.beans.factory.annotation.Autowired
import org.springframework.boot.DefaultApplicationArguments
import org.springframework.boot.test.context.SpringBootTest
import org.springframework.context.annotation.Import
import org.springframework.jdbc.core.simple.JdbcClient
import org.springframework.test.context.ActiveProfiles
import kotlin.test.assertEquals

/**
 * The seed of compose loads the people of the spec, finds each by the issuer
 * and subject of their ID token, and adds nothing when it runs again.
 */
@SpringBootTest(properties = ["jjforge.seed.file=../../deploy/twins/seed.yaml"])
@ActiveProfiles("seed")
@Import(TestcontainersConfiguration::class)
class SeedTest(
    @Autowired private val jdbc: JdbcClient,
    @Autowired private val seed: Seed,
) {
    @Test
    fun `the seed holds the orgs, people, and identities of the spec`() {
        val expected = mapOf("org" to 3L, "principal" to 4L, "member" to 4L, "identity" to 7L)
        assertEquals(expected, counts())
    }

    @Test
    fun `an identity names its person by issuer and subject`() {
        val name =
            jdbc
                .sql(
                    """
                    SELECT p.name FROM identity.identity i
                    JOIN identity.principal p ON p.id = i.principal_id
                    WHERE i.issuer = ? AND i.subject = ?
                    """,
                ).params("http://oidc.localhost:8090/acme", "acme-member")
                .query(String::class.java)
                .single()

        assertEquals("acme-member", name)
    }

    @Test
    fun `a second run adds nothing`() {
        val before = counts()

        seed.run(DefaultApplicationArguments())

        assertEquals(before, counts())
    }

    private fun counts() =
        listOf("org", "principal", "member", "identity").associateWith { table ->
            jdbc
                .sql("SELECT count(*) FROM identity.$table")
                .query { row, _ -> row.getLong(1) }
                .single()
        }
}
