import hxb.Hxb;

/**
	Lists the contents of an HXB archive.

	  haxe -cp ../src -main ListArchive --interp -- ../../_fixtures/main.hxb
**/
class ListArchive {
	static function main() {
		final path = Sys.args()[0] != null ? Sys.args()[0] : "../_fixtures/main.hxb";
		final arc = Hxb.loadArchive(path);
		Sys.println('$path — ${arc.count()} modules, targets: ${arc.targets().join(", ")}\n');
		for (target in arc.targets()) {
			Sys.println('[$target]');
			final mods = arc.modulesOf(target);
			mods.sort((a, b) -> a.dotPath() < b.dotPath() ? -1 : 1);
			for (m in mods) {
				final bytes = arc.moduleBytes(m);
				Sys.println('  ${m.dotPath()}  (${bytes.length} bytes)');
			}
		}
	}
}
