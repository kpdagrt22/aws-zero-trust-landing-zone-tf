import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import software.amazon.event.ruler.Machine;

/** Reads {"patterns": {name: pattern}, "events": [event]}, and prints for each event the names that match. */
public class Match {
  public static void main(String[] args) throws Exception {
    ObjectMapper json = new ObjectMapper();
    JsonNode input = json.readTree(System.in);
    Machine machine = new Machine();
    for (var pattern : input.get("patterns").properties()) {
      machine.addRule(pattern.getKey(), pattern.getValue().toString());
    }
    for (JsonNode event : input.get("events")) {
      System.out.println(json.writeValueAsString(machine.rulesForJSONEvent(event.toString())));
    }
  }
}
