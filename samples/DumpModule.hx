import hxb.Hxb;
import hxb.HxbModuleType;
import hxb.tools.TypeTools;
import hxb.print.TypedExprPrinter;

/**
	Decodes one module from an archive and prints its types, fields and the
	pretty-printed body of every field.

	  haxe -cp ../src -main DumpModule --interp -- ../../_fixtures/main.hxb pack.Helper
**/
class DumpModule {
	static function main() {
		final args = Sys.args();
		final path = args[0] != null ? args[0] : "../_fixtures/main.hxb";
		final want = args[1] != null ? args[1] : "pack.Helper";

		final arc = Hxb.loadArchive(path);
		final ref = arc.findModule(want);
		if (ref == null) {
			Sys.println('Module "$want" not found. Available: ' + arc.modules().map(m -> m.dotPath()).join(", "));
			Sys.exit(1);
		}
		final m = arc.decode(ref);
		Sys.println('module ${m.dotPath()}   (${m.file})\n');

		for (t in m.types)
			switch (t) {
				case MClass(c):
					Sys.println('class ${c.path.dotPath()}' + (c.superClass != null ? " extends " + c.superClass.t.dotPath() : ""));
					dumpFields("static", c.statics);
					dumpFields("", c.fields);
					if (c.constructor != null) dumpFields("", [c.constructor]);
				case MEnum(e):
					Sys.println('enum ${e.path.dotPath()} { ${e.constructors.map(ct -> ct.name).join("; ")} }');
				case MAbstract(a):
					Sys.println('abstract ${a.path.dotPath()}(${TypeTools.toString(a.underlyingThis)})'
						+ (a.from.length > 0 ? " from " + a.from.map(TypeTools.toString).join(",") : "")
						+ (a.to.length > 0 ? " to " + a.to.map(TypeTools.toString).join(",") : ""));
				case MTypedef(td):
					Sys.println('typedef ${td.path.dotPath()} = ${TypeTools.toString(td.type)}');
			}
	}

	static function dumpFields(prefix:String, fields:Array<hxb.HxbClassField>) {
		for (cf in fields) {
			final pre = prefix == "" ? "  " : '  $prefix ';
			Sys.println('$pre${cf.name} : ${TypeTools.toString(cf.type)}');
			if (cf.expr != null) {
				final src = TypedExprPrinter.print(cf.expr.expr);
				for (line in src.split("\n"))
					Sys.println("      " + line);
			}
		}
	}
}
