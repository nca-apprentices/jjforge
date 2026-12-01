package dev.nca.jjforge

import com.tngtech.archunit.base.DescribedPredicate
import com.tngtech.archunit.core.domain.JavaClass
import com.tngtech.archunit.core.domain.JavaMethod
import com.tngtech.archunit.core.domain.JavaModifier
import com.tngtech.archunit.core.importer.ImportOption
import com.tngtech.archunit.junit.AnalyzeClasses
import com.tngtech.archunit.junit.ArchTest
import com.tngtech.archunit.lang.ArchCondition
import com.tngtech.archunit.lang.ConditionEvents
import com.tngtech.archunit.lang.SimpleConditionEvent
import com.tngtech.archunit.lang.syntax.ArchRuleDefinition.classes
import com.tngtech.archunit.lang.syntax.ArchRuleDefinition.fields
import com.tngtech.archunit.lang.syntax.ArchRuleDefinition.methods
import com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses
import com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noMethods
import com.tngtech.archunit.library.Architectures.layeredArchitecture
import com.tngtech.archunit.library.GeneralCodingRules
import org.springframework.beans.factory.annotation.Value
import org.springframework.boot.context.properties.ConfigurationProperties
import org.springframework.context.event.EventListener
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate
import org.springframework.modulith.events.ApplicationModuleListener
import org.springframework.stereotype.Component
import org.springframework.transaction.event.TransactionalEventListener
import org.springframework.validation.annotation.Validated
import org.springframework.web.bind.annotation.RestController
import org.springframework.web.client.RestTemplate

/**
 * The server's code rules that the compiler doesn't check, as ADR 0003 and
 * ADR 0005 decide. ControllerContractTest holds the rules for controllers.
 */
@AnalyzeClasses(
    packages = ["dev.nca.jjforge"],
    importOptions = [ImportOption.DoNotIncludeTests::class],
)
class ArchitectureTest {
    @ArchTest
    val settingsComeFromProperties =
        noClasses()
            .should()
            .dependOnClassesThat()
            .areAssignableTo(Value::class.java)
            .because(
                "a setting is a field of a validated @ConfigurationProperties class, not an @Value",
            )

    @ArchTest
    val propertiesAreValidated =
        classes()
            .that()
            .areAnnotatedWith(ConfigurationProperties::class.java)
            .should()
            .haveSimpleNameEndingWith("Properties")
            .andShould()
            .beAnnotatedWith(Validated::class.java)
            .because("an invalid setting must stop the server at startup")

    @ArchTest
    val componentsUseConstructorInjection =
        fields()
            .that()
            .areDeclaredInClassesThat()
            .areMetaAnnotatedWith(Component::class.java)
            .should()
            .beFinal()
            .because(
                "a component receives its dependencies through its constructor, " +
                    "never through a field or lateinit",
            )

    @ArchTest
    val modulesHaveLayers =
        classes()
            .should()
            .resideInAnyPackage(
                "dev.nca.jjforge",
                "dev.nca.jjforge.*",
                "dev.nca.jjforge.*.web..",
                "dev.nca.jjforge.*.application..",
                "dev.nca.jjforge.*.domain..",
                "dev.nca.jjforge.*.persistence..",
                "dev.nca.jjforge.*.client..",
                "dev.nca.jjforge.api..",
                "dev.nca.jjforge.*.v1..",
            ).because(
                "a module is its API and the layers web, application, domain, " +
                    "persistence, and client",
            )

    @ArchTest
    val layersPointInward =
        layeredArchitecture()
            .consideringOnlyDependenciesInLayers()
            .withOptionalLayers(true)
            .layer("API")
            .definedBy("dev.nca.jjforge.*")
            .layer("Web")
            .definedBy("dev.nca.jjforge.*.web..")
            .layer("Application")
            .definedBy("dev.nca.jjforge.*.application..")
            .layer("Domain")
            .definedBy("dev.nca.jjforge.*.domain..")
            .layer("Persistence")
            .definedBy("dev.nca.jjforge.*.persistence..")
            .layer("Client")
            .definedBy("dev.nca.jjforge.*.client..")
            .whereLayer("Web")
            .mayNotBeAccessedByAnyLayer()
            .whereLayer("Application")
            .mayNotBeAccessedByAnyLayer()
            .whereLayer("Persistence")
            .mayOnlyBeAccessedByLayers("Application")
            .whereLayer("Client")
            .mayOnlyBeAccessedByLayers("Application")
            .whereLayer("Domain")
            .mayOnlyBeAccessedByLayers("Web", "Application", "Persistence", "Client")
            .because(
                "a layer uses only the layers below it, web reaches application only " +
                    "through the module's API, and the API uses none",
            )

    @ArchTest
    val domainIsPlain =
        noClasses()
            .that()
            .resideInAPackage("dev.nca.jjforge.*.domain..")
            .should()
            .dependOnClassesThat()
            .resideInAnyPackage(
                "org.springframework..",
                "jakarta..",
                "java.sql..",
                "io.grpc..",
                "com.google.protobuf..",
                "dev.nca.jjforge.api..",
                "dev.nca.jjforge.*.v1..",
            ).because("the domain holds the rules, and the other layers hold the frameworks")
            .allowEmptyShould(true)

    @ArchTest
    val apiHoldsNoComponent =
        noClasses()
            .that()
            .resideInAPackage("dev.nca.jjforge.*")
            .and()
            .resideOutsideOfPackage("dev.nca.jjforge.api")
            .should()
            .beMetaAnnotatedWith(Component::class.java)
            .because(
                "a module's top-level package is its API, and its components belong in a layer",
            )

    @ArchTest
    val apiNamesOnlyApiTypes =
        classes()
            .that()
            .resideInAPackage("dev.nca.jjforge.*")
            .and()
            .resideOutsideOfPackage("dev.nca.jjforge.api")
            .should()
            .onlyDependOnClassesThat()
            .resideInAnyPackage(
                "dev.nca.jjforge.*",
                "kotlin..",
                "java..",
                "org.jetbrains.annotations..",
                "org.springframework.modulith",
            ).because(
                "a module's API names only API types, so the code behind it changes freely, " +
                    "as ADR 0008 decides",
            )

    @ArchTest
    val controllersCallTheApiOnce =
        methods()
            .that()
            .areDeclaredInClassesThat()
            .areAnnotatedWith(RestController::class.java)
            .and()
            .areDeclaredInClassesThat()
            .areNotInterfaces()
            .should(callAtMostOneApiMethod())
            .because(
                "a controller maps the request, calls its module's API once, and maps the " +
                    "result, as ADR 0008 decides",
            ).allowEmptyShould(true)

    @ArchTest
    val implementationsOnlyOverride =
        methods()
            .that()
            .areDeclaredInClassesThat()
            .resideInAnyPackage("dev.nca.jjforge.*.web..", "dev.nca.jjforge.*.application..")
            .and()
            .areDeclaredInClassesThat(implementApi())
            .should(overrideTheApi())
            .because(
                "an implementation of an API declares nothing beside it, as ADR 0008 decides",
            ).allowEmptyShould(true)

    @ArchTest
    val controllersLiveInWeb =
        classes()
            .that()
            .areAnnotatedWith(RestController::class.java)
            .and()
            .areNotInterfaces()
            .should()
            .resideInAPackage("dev.nca.jjforge.*.web..")
            .because("a controller serves HTTP, and no other layer may call it")

    @ArchTest
    val contractStaysInWeb =
        noClasses()
            .that()
            .resideOutsideOfPackages("dev.nca.jjforge.*.web..", "dev.nca.jjforge.api..")
            .should()
            .dependOnClassesThat()
            .resideInAPackage("dev.nca.jjforge.api..")
            .because("web maps the REST contract's models to the application's types")

    @ArchTest
    val stubsStayInClient =
        noClasses()
            .that()
            .resideOutsideOfPackages("dev.nca.jjforge.*.client..", "dev.nca.jjforge.*.v1..")
            .should()
            .dependOnClassesThat()
            .resideInAPackage("dev.nca.jjforge.*.v1..")
            .because("client maps the gRPC messages to the application's types")

    @ArchTest
    val repositoriesLiveInPersistence =
        classes()
            .that()
            .areAssignableTo("org.springframework.data.repository.Repository")
            .should()
            .resideInAPackage("dev.nca.jjforge.*.persistence..")
            .because("persistence owns the module's tables")
            .allowEmptyShould(true)

    @ArchTest
    val listenersLiveInApplication =
        methods()
            .that()
            .areAnnotatedWith(ApplicationModuleListener::class.java)
            .should()
            .beDeclaredInClassesThat()
            .resideInAPackage("dev.nca.jjforge.*.application..")
            .because("a listener runs a use case in its own transaction")
            .allowEmptyShould(true)

    @ArchTest
    val modulesListenWithModulith =
        noMethods()
            .should()
            .beAnnotatedWith(EventListener::class.java)
            .orShould()
            .beAnnotatedWith(TransactionalEventListener::class.java)
            .because(
                "@ApplicationModuleListener runs after the commit, and the registry retries it",
            )

    @ArchTest
    val modernClients =
        noClasses()
            .should()
            .dependOnClassesThat()
            .areAssignableTo(RestTemplate::class.java)
            .orShould()
            .dependOnClassesThat()
            .areAssignableTo(JdbcTemplate::class.java)
            .orShould()
            .dependOnClassesThat()
            .areAssignableTo(NamedParameterJdbcTemplate::class.java)
            .because("RestClient and JdbcClient replace the template classes")

    @ArchTest
    val timeIsJavaTime =
        noClasses()
            .should()
            .dependOnClassesThat()
            .belongToAnyOf(
                java.util.Date::class.java,
                java.util.Calendar::class.java,
                java.sql.Timestamp::class.java,
            ).because("java.time holds every instant and date")

    // A line written past SLF4J reaches no log store as JSON and carries no
    // trace.
    @ArchTest
    val logsGoThroughSlf4j = GeneralCodingRules.NO_CLASSES_SHOULD_ACCESS_STANDARD_STREAMS

    @ArchTest
    val logsSkipJavaUtilLogging = GeneralCodingRules.NO_CLASSES_SHOULD_USE_JAVA_UTIL_LOGGING

    @ArchTest
    val tracingIsCrossCutting =
        noClasses()
            .that()
            .resideOutsideOfPackage("dev.nca.jjforge.telemetry..")
            .should()
            .dependOnClassesThat()
            .resideInAnyPackage("io.micrometer.tracing..", "io.opentelemetry..")
            .because(
                "every request is traced by the telemetry module, so no other code touches a trace",
            )

    // Calls and method references both count, since Kotlin passes a method
    // as a reference, such as `let(sessions::revoke)`.
    private fun callAtMostOneApiMethod() =
        object : ArchCondition<JavaMethod>("call at most one method of a module's API") {
            override fun check(
                method: JavaMethod,
                events: ConditionEvents,
            ) {
                val targets =
                    method.methodCallsFromSelf.map { it.target } +
                        method.methodReferencesFromSelf.map { it.target }
                val api = targets.filter { isModuleApi(it.owner) }.map { it.fullName }
                if (api.size > 1) {
                    val message = "${method.fullName} calls $api"
                    events.add(SimpleConditionEvent.violated(method, message))
                }
            }
        }

    private fun implementApi() =
        object : DescribedPredicate<JavaClass>("implement a module's API or the REST contract") {
            override fun test(owner: JavaClass) = apiInterfaces(owner).isNotEmpty()
        }

    // A controller holds nothing but its operations. A service may keep
    // private helpers, and only its public methods must belong to the API.
    private fun overrideTheApi() =
        object : ArchCondition<JavaMethod>("override a method of the API it implements") {
            override fun check(
                method: JavaMethod,
                events: ConditionEvents,
            ) {
                val owner = method.owner
                val controller = owner.isAnnotatedWith(RestController::class.java)
                val public = JavaModifier.PUBLIC in method.modifiers
                if (JavaModifier.SYNTHETIC in method.modifiers || !(controller || public)) {
                    return
                }

                val overrides =
                    apiInterfaces(owner).any { api ->
                        api.methods.any {
                            it.name == method.name &&
                                it.rawParameterTypes == method.rawParameterTypes
                        }
                    }
                if (!overrides) {
                    val message = "${method.fullName} overrides no method of its API"
                    events.add(SimpleConditionEvent.violated(method, message))
                }
            }
        }

    private fun apiInterfaces(owner: JavaClass) =
        owner.allRawInterfaces.filter {
            isModuleApi(it) || it.packageName == "dev.nca.jjforge.api"
        }

    private fun isModuleApi(owner: JavaClass) =
        owner.isInterface && MODULE_API.matches(owner.packageName)

    private companion object {
        // A module's top-level package, apart from the generated REST interfaces.
        val MODULE_API = Regex("""dev\.nca\.jjforge\.(?!api$)[a-z]+""")
    }
}
