import hxb.*;
import hxb.HxbModuleType;
import hxb.HxbClassField;
import hxb.Typed;

/** Eyeball that decoded content is meaningful, not just non-crashing. **/
class Sanity {
	static function main() {
		final arc = HxbArchive.load("../_fixtures/main.hxb");
		final ref = arc.findModule("pack.Helper");
		Sys.println("module: " + ref);
		final m = arc.decode(ref);
		Sys.println('file: ${m.file}');
		Sys.println('types: ${m.types.length}, classRefs: ${m.classRefs.length}, anons: ${m.anons.length}');
		for (t in m.types)
			switch (t) {
				case MClass(c):
					Sys.println('  class ${c.path.dotPath()}  fields=${c.fields.length} statics=${c.statics.length} super=${c.superClass == null ? "-" : c.superClass.t.dotPath()}');
					for (cf in c.statics)
						Sys.println('    static ${cf.name} : ${typeStr(cf.type)}  kind=${cf.kind}  hasExpr=${cf.expr != null}');
				case MEnum(e):
					Sys.println('  enum ${e.path.dotPath()}  ctors=[${e.constructors.map(c -> c.name).join(", ")}]');
				case MAbstract(a):
					Sys.println('  abstract ${a.path.dotPath()}  this=${typeStr(a.underlyingThis)} from=${a.from.length} to=${a.to.length} ops=${a.ops.length} unops=${a.unops.length}');
				case MTypedef(td):
					Sys.println('  typedef ${td.path.dotPath()} = ${typeStr(td.type)}');
			}
		// Show one decoded expression head
		final helper = switch (m.findType("Helper")) { case MClass(c): c; case _: null; };
		for (cf in helper.statics)
			if (cf.name == "suffix" && cf.expr != null) {
				Sys.println('\nsuffix() body head: ${exprHead(cf.expr.expr)}');
			}
	}

	static function typeStr(t:HxbType):String {
		return switch (t) {
			case TInst(c, p): c.dotPath() + paramStr(p);
			case TAbstract(a, p): a.dotPath() + paramStr(p);
			case TEnum(e, p): e.dotPath() + paramStr(p);
			case TType(td, p): td.dotPath() + paramStr(p);
			case TFun(args, ret): "(" + args.map(a -> a.name + ":" + typeStr(a.t)).join(", ") + ") -> " + typeStr(ret);
			case TInt: "Int";
			case TFloat: "Float";
			case TBool: "Bool";
			case TString: "String";
			case TVoid: "Void";
			case TDynamicAny: "Dynamic";
			case TAnon(_): "{...}";
			case _: Std.string(t);
		}
	}

	static function paramStr(p:Array<HxbType>):String
		return p.length == 0 ? "" : "<" + p.map(typeStr).join(", ") + ">";

	static function exprHead(e:HxbTypedExpr):String {
		return switch (e.expr) {
			case TFunction(tf): "TFunction(args=" + tf.args.map(a -> a.v.name).join(",") + ") => " + exprHead(tf.expr);
			case TReturn(e2): "TReturn(" + (e2 == null ? "" : exprHead(e2)) + ")";
			case TBinop(op, _, _): "TBinop(" + op + ")";
			case TBlock(el): "TBlock(" + el.length + " exprs)";
			case other: Std.string(other).substr(0, 60);
		}
	}
}
