@:build(MacroConvertTest.run())
class Dummy {}

/** Drives the ToMacro build-macro test. **/
class MacroConvertMain {
	static function main() {
		Sys.println("(runtime) ToMacro build-macro completed at compile time");
	}
}
