import hxb.Hxb;

/** Decodes every module in archives produced for several compile targets. **/
class CrossTarget {
	static final BASE = "../_fixtures/targets/";

	static function main() {
		var anyFail = false;
		for (t in ["interp", "js", "python"]) {
			final path = BASE + t + ".hxb";
			final arc = Hxb.loadArchive(path);
			Sys.println('[$t] ${arc.count()} modules, targets inside: ${arc.targets().join(", ")}');
			var ok = 0, fail = 0, nodes = 0;
			for (ref in arc.modules()) {
				try {
					final m = arc.decode(ref);
					final b = arc.moduleBytes(ref);
					if (hxb.ChunkedModule.read(b).write().compare(b) != 0)
						throw "container not byte-exact";
					for (e in Hxb.fieldExprs(m))
						nodes += hxb.tools.TypedExprTools.count(e.expr);
					ok++;
				} catch (e) {
					fail++;
					anyFail = true;
					Sys.println('  FAIL $ref : $e');
				}
			}
			Sys.println('   -> decoded $ok ok, $fail failed, $nodes texpr nodes');
		}
		Sys.println(anyFail ? "\nCROSS-TARGET FAILURES" : "\nALL TARGET ARCHIVES DECODED OK");
		if (anyFail) Sys.exit(1);
	}
}
