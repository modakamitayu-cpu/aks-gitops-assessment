
package com.example.assessment;

import java.nio.file.Files;
import java.nio.file.Path;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.web.servlet.MockMvc;

import static org.junit.jupiter.api.Assertions.*;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;

@SpringBootTest
@AutoConfigureMockMvc
class ApiControllerTest {

    @Autowired
    MockMvc mvc;

    @TempDir
    Path temp;

    @Test
    void hello() throws Exception {
        mvc.perform(get("/api/hello"))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.message").exists());
    }

    @Test
    void localHealth() throws Exception {
        mvc.perform(get("/api/health"))
            .andExpect(status().isOk())
            .andExpect(jsonPath("$.status").value("UP"));
    }

    @Test
    void missingRequiredSecret() {
        var api = new ApiController(
            true,
            temp.resolve("missing").toString()
        );

        assertEquals(
            503,
            api.health().getStatusCode().value()
        );
    }

    @Test
    void mountedSecretNeverReturned() throws Exception {

        Path secret = Files.writeString(
            temp.resolve("test-key"),
            "test-only-value"
        );

        var api = new ApiController(true, secret.toString());

        assertEquals(
            200,
            api.health().getStatusCode().value()
        );

        assertEquals(
            true,
            api.health().getBody().get("secretMounted")
        );

        assertFalse(
            api.health().getBody().toString()
                .contains("test-only-value")
        );
    }
}
