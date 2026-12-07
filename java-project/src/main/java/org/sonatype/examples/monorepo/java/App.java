package org.sonatype.examples.monorepo.java;

import java.io.File;

import com.google.common.io.Files;
import org.yaml.snakeyaml.Yaml;

/**
 * Java reachability example: calls vulnerable methods of guava and snakeyaml.
 * log4j-core and bcprov are on the classpath but never called (expected not reachable).
 */
public class App
{
  public static void main(final String[] args) {
    File dir = createTempDirectory();
    try {
      System.out.println("Created temporary directory: " + dir);
      System.out.println("Parsed YAML: " + parseYaml("name: java-project\nvalue: 42"));
    }
    finally {
      dir.delete();
    }
  }

  // CVE-2023-2976
  private static File createTempDirectory() {
    return Files.createTempDir();
  }

  // CVE-2022-1471
  private static Object parseYaml(final String content) {
    return new Yaml().load(content);
  }
}
