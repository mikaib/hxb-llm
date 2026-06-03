import hxb.Hxb;
import hxb.HxbArchive;

/**
	Manipulation + writing: copies an archive keeping only modules whose dotted
	path starts with a given prefix, and writes a new, smaller, Haxe-readable
	archive. Module payloads are preserved byte-for-byte.

	  haxe -cp ../src -main StripArchive --interp -- ../../_fixtures/main.hxb pack out.hxb
**/
class StripArchive {
	static function main() {
		final args = Sys.args();
		final path = args[0] != null ? args[0] : "../_fixtures/main.hxb";
		final prefix = args[1] != null ? args[1] : "pack";
		final outPath = args[2] != null ? args[2] : "stripped.hxb";

		final src = Hxb.loadArchive(path);
		final out = HxbArchive.empty();
		var kept = 0;
		for (ref in src.modules())
			if (StringTools.startsWith(ref.dotPath(), prefix)) {
				out.put(ref.entryPath, src.moduleBytes(ref));
				kept++;
			}
		out.save(outPath);
		Sys.println('Kept $kept of ${src.count()} modules (prefix "$prefix") -> $outPath');

		// prove it re-reads
		final check = Hxb.loadArchive(outPath);
		Sys.println('Re-opened $outPath: ${check.count()} modules: ${check.modules().map(m -> m.dotPath()).join(", ")}');
	}
}
