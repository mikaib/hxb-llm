/** Tiny cross-target stdout/exit shim so the test suite runs on sys targets and on Node. **/
class Log {
	public static function println(s:String):Void {
		#if sys
		Sys.println(s);
		#elseif js
		js.Syntax.code("console.log({0})", s);
		#else
		trace(s);
		#end
	}

	public static function exit(code:Int):Void {
		#if sys
		Sys.exit(code);
		#elseif js
		js.Syntax.code("process.exit({0})", code);
		#else
		if (code != 0)
			throw "exit " + code;
		#end
	}
}
