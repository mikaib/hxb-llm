import hxb.HxbArchive;

/** Reads an archive and writes it back out via hxb (for the --hxb-lib interop test). **/
class Rewrite {
	static function main() {
		final a = Sys.args();
		final src = a[0] != null ? a[0] : "../_fixtures/targets/interp.hxb";
		final dst = a[1] != null ? a[1] : "/tmp/our-interp.hxb";
		final arc = HxbArchive.read(sys.io.File.getBytes(src));
		sys.io.File.saveBytes(dst, arc.write());
		Sys.println('rewrote $src -> $dst (${arc.count()} modules)');
	}
}
