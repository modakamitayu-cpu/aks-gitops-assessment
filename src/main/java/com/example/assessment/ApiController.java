package com.example.assessment;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class ApiController {
    private final boolean secretRequired;
    private final Path secretPath;
    public ApiController(@Value("${app.secret-required:false}") boolean secretRequired,
                         @Value("${app.secret-path:/mnt/secrets-store/demo-api-key}") String secretPath) {
        this.secretRequired = secretRequired;
        this.secretPath = Path.of(secretPath);
    }
    @GetMapping("/api/hello")
    public Map<String, String> hello() {
        return Map.of("message", "Hello from AKS GitOps!", "release", "v3");
    }
    @GetMapping("/api/health")
    public ResponseEntity<Map<String, Object>> health() {
        boolean available;
        try { available = Files.isReadable(secretPath) && Files.size(secretPath) > 0; }
        catch (IOException | SecurityException e) { available = false; }
        boolean healthy = !secretRequired || available;
        // Never return, log or serialize the secret itself.
        return ResponseEntity.status(healthy ? 200 : 503).body(Map.of(
            "status", healthy ? "UP" : "DOWN",
            "secretRequired", secretRequired,
            "secretMounted", available));
    }
}
