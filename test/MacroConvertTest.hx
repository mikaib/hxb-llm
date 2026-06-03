#if macro
import hxb.Typed;
import hxb.HxbType;
import hxb.Pos;
import haxe.macro.Context;
import haxe.macro.Expr;

/**
	Verifies `hxb.convert.ToMacro` builds real `haxe.macro.TypedExpr` values.
	Used as a `@:build` macro (full Context available) from `MacroConvertMain`.
**/
class MacroConvertTest {
	public static function run():Array<Field> {
		final p = new Pos("Test.hx", 0, 5);
		final five = new HxbTypedExpr(TConst(HxbTConstant.TInt(5)), HxbType.TInt, p);
		final hello = new HxbTypedExpr(TConst(HxbTConstant.TString("hi")), HxbType.TString, p);
		final sum = new HxbTypedExpr(TBinop(OpAdd, five, five), HxbType.TInt, p);
		final blk = new HxbTypedExpr(TBlock([sum, hello]), HxbType.TString, p);

		final r = hxb.convert.ToMacro.typedExpr(blk);

		var ok = true;
		switch (r.expr) {
			case TBlock(el) if (el.length == 2):
				switch (el[0].expr) {
					case TBinop(OpAdd, a, b):
						switch [a.expr, b.expr] {
							case [TConst(TInt(5)), TConst(TInt(5))]:
							case _: ok = false;
						}
					case _: ok = false;
				}
				switch (el[1].expr) {
					case TConst(TString("hi")):
					case _: ok = false;
				}
			case _: ok = false;
		}
		final intResolved = switch (hxb.convert.ToMacro.type(HxbType.TInt)) {
			case TAbstract(a, _): a.get().name == "Int";
			case _: false;
		}

		if (ok && intResolved)
			Sys.println("MACRO CONVERT OK");
		else
			Context.error("ToMacro conversion mismatch (struct=" + ok + ", int=" + intResolved + ")", Context.currentPos());
		return Context.getBuildFields();
	}
}
#end
