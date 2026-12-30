package dev.nca.jjforge.identity.application

import jakarta.validation.constraints.NotBlank
import org.springframework.boot.context.properties.ConfigurationProperties
import org.springframework.validation.annotation.Validated

/** The seed file that the profile `seed` loads, as compose mounts it. */
@ConfigurationProperties("jjforge.seed")
@Validated
data class SeedProperties(
    @field:NotBlank val file: String = "deploy/twins/seed.yaml",
)
