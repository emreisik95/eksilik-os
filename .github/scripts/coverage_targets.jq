# Accept the original app-only file when comparing against older commits.
def coverage_targets:
  (if type == "object" then [.] else . end)
  | if type != "array" or length == 0 or
       any(.[]; (.target | type != "string" or length == 0) or
                (.minimumLineCoverage | type != "number" or . < 0 or . > 100)) or
       (map(.target) | length != (unique | length))
    then error("Invalid coverage baseline")
    else .
    end;
