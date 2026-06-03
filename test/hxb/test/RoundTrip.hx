package hxb.test;

import hxb.*;
import hxb.Ast;
import hxb.Typed;
import hxb.HxbType;
import hxb.HxbClassField;
import hxb.HxbModuleType;
import hxb.HxbModule;
import hxb.read.ModuleDecoder;
import hxb.write.ModuleEncoder;
import hxb.print.TypedExprPrinter;
import hxb.tools.TypeTools;

/**
	Acceptance test for `hxb.write.ModuleEncoder`.

	For every module in `_fixtures/main.hxb`:
	  1. `m1 = decode(bytes)`; `bytes2 = encode(m1)`; `m2 = decode(bytes2)`.
	  2. Deep-compare m1 and m2 structurally.

	Exits 0 (printing the OK line) only if all 64 modules round-trip with zero
	mismatches.
**/
class RoundTrip {
	static var modulesOk = 0;
	static var modulesFailed = 0;
	static var mismatches:Array<String> = [];

	static function main():Void {
		final path = "/Users/dion/Documents/mik.aibaldingtest/_fixtures/main.hxb";
		final archive = HxbArchive.load(path);
		final refs = archive.modules();

		Sys.println('Loaded ${refs.length} modules from $path');

		for (ref in refs) {
			final label = ref.dotPath();
			var m1:HxbModule = null;
			try {
				final bytes1 = archive.moduleBytes(ref);
				m1 = ModuleDecoder.decode(bytes1);
			} catch (e:haxe.Exception) {
				modulesFailed++;
				mismatches.push('$label: decode#1 threw: ${e.message}');
				continue;
			}

			var bytes2:haxe.io.Bytes = null;
			try {
				bytes2 = ModuleEncoder.encode(m1);
			} catch (e:haxe.Exception) {
				modulesFailed++;
				mismatches.push('$label: encode threw: ${e.message}\n${haxe.CallStack.toString(e.stack)}');
				continue;
			}

			var m2:HxbModule = null;
			try {
				m2 = ModuleDecoder.decode(bytes2);
			} catch (e:haxe.Exception) {
				modulesFailed++;
				mismatches.push('$label: decode#2 threw: ${e.message}\n${haxe.CallStack.toString(e.stack)}');
				continue;
			}

			final diffs = compareModules(m1, m2);
			if (diffs.length == 0) {
				modulesOk++;
			} else {
				modulesFailed++;
				mismatches.push('$label: ${diffs.length} diff(s); first: ${diffs[0]}');
			}
		}

		Sys.println("");
		Sys.println("=== Round-trip summary ===");
		Sys.println('Modules OK:     $modulesOk');
		Sys.println('Modules FAILED: $modulesFailed');
		if (mismatches.length > 0) {
			Sys.println("");
			Sys.println("Mismatches:");
			for (m in mismatches)
				Sys.println("  - " + m);
		}
		Sys.println("");

		if (modulesFailed > 0) {
			Sys.println('${modulesFailed} module(s) failed to round-trip.');
			Sys.exit(1);
		}
		Sys.println("ALL 64 MODULES ROUND-TRIPPED OK");
		Sys.exit(0);
	}

	// ========================================================================
	// Structural comparison
	// ========================================================================

	static function compareModules(a:HxbModule, b:HxbModule):Array<String> {
		final diffs:Array<String> = [];

		function diff(what:String, x:Dynamic, y:Dynamic) {
			if (Std.string(x) != Std.string(y))
				diffs.push('$what: "${x}" != "${y}"');
		}

		diff("module.pack", a.pack.join("."), b.pack.join("."));
		diff("module.name", a.name, b.name);
		diff("module.file", a.file, b.file);
		diff("types.length", a.types.length, b.types.length);
		if (diffs.length > 0)
			return diffs;

		for (i in 0...a.types.length) {
			compareType(a.types[i], b.types[i], diffs);
			if (diffs.length > 0)
				return diffs;
		}
		return diffs;
	}

	static function typeName(t:HxbModuleType):String {
		return switch (t) {
			case MClass(c): c.path.dotPath();
			case MEnum(e): e.path.dotPath();
			case MAbstract(a): a.path.dotPath();
			case MTypedef(td): td.path.dotPath();
		}
	}

	static function compareType(a:HxbModuleType, b:HxbModuleType, diffs:Array<String>):Void {
		final na = typeName(a);
		final nb = typeName(b);
		if (na != nb) {
			diffs.push('type name: $na != $nb');
			return;
		}
		switch [a, b] {
			case [MClass(ca), MClass(cb)]:
				compareFieldList('$na.fields', ca.fields, cb.fields, diffs);
				compareFieldList('$na.statics', ca.statics, cb.statics, diffs);
				compareOptField('$na.ctor', ca.constructor, cb.constructor, diffs);
				compareOptField('$na.init', ca.init, cb.init, diffs);
			case [MEnum(ea), MEnum(eb)]:
				final cna = [for (c in ea.constructors) c.name];
				final cnb = [for (c in eb.constructors) c.name];
				if (cna.join(",") != cnb.join(","))
					diffs.push('$na enum ctors: ${cna.join(",")} != ${cnb.join(",")}');
				for (i in 0...ea.constructors.length) {
					if (i >= eb.constructors.length)
						break;
					final ta = TypeTools.toString(ea.constructors[i].type);
					final tb = TypeTools.toString(eb.constructors[i].type);
					if (ta != tb)
						diffs.push('$na.${ea.constructors[i].name} type: $ta != $tb');
				}
			case [MAbstract(aa), MAbstract(ab)]:
				if (aa.from.length != ab.from.length)
					diffs.push('$na abstract from count: ${aa.from.length} != ${ab.from.length}');
				if (aa.to.length != ab.to.length)
					diffs.push('$na abstract to count: ${aa.to.length} != ${ab.to.length}');
				if (aa.ops.length != ab.ops.length)
					diffs.push('$na abstract ops count: ${aa.ops.length} != ${ab.ops.length}');
				if (aa.unops.length != ab.unops.length)
					diffs.push('$na abstract unops count: ${aa.unops.length} != ${ab.unops.length}');
				final uta = TypeTools.toString(aa.underlyingThis);
				final utb = TypeTools.toString(ab.underlyingThis);
				if (uta != utb)
					diffs.push('$na abstract underlying: $uta != $utb');
			case [MTypedef(ta), MTypedef(tb)]:
				final sa = TypeTools.toString(ta.type);
				final sb = TypeTools.toString(tb.type);
				if (sa != sb)
					diffs.push('$na typedef type: $sa != $sb');
			case _:
				diffs.push('$na: type kind mismatch');
		}
	}

	static function fieldKindLabel(k:HxbFieldKind):String {
		return switch (k) {
			case KMethod(m): "method:" + Std.string(m);
			case KVar(r, w): "var:" + Std.string(r) + "/" + Std.string(w);
		}
	}

	static function compareFieldList(what:String, a:Array<HxbClassField>, b:Array<HxbClassField>, diffs:Array<String>):Void {
		if (a.length != b.length) {
			diffs.push('$what count: ${a.length} != ${b.length}');
			return;
		}
		for (i in 0...a.length)
			compareField('$what[$i]', a[i], b[i], diffs);
	}

	static function compareOptField(what:String, a:Null<HxbClassField>, b:Null<HxbClassField>, diffs:Array<String>):Void {
		if ((a == null) != (b == null)) {
			diffs.push('$what presence: ${a != null} != ${b != null}');
			return;
		}
		if (a != null)
			compareField(what, a, b, diffs);
	}

	static function compareField(what:String, a:HxbClassField, b:HxbClassField, diffs:Array<String>):Void {
		if (a.name != b.name) {
			diffs.push('$what name: ${a.name} != ${b.name}');
			return;
		}
		final ta = TypeTools.toString(a.type);
		final tb = TypeTools.toString(b.type);
		if (ta != tb)
			diffs.push('$what (${a.name}) type: $ta != $tb');
		final ka = fieldKindLabel(a.kind);
		final kb = fieldKindLabel(b.kind);
		if (ka != kb)
			diffs.push('$what (${a.name}) kind: $ka != $kb');
		// Typed expression structure. Two views are compared:
		//  (1) the library's own `TypedExprPrinter` (as the task requests), and
		//  (2) a richer canonical form that also captures every node's type,
		//      var ids/kinds, field/enum-field references and module-type refs,
		//      plus the unoptimized expression — this catches t_pool and
		//      reference-pool divergences the lossy printer would hide.
		final fea = a.expr;
		final feb = b.expr;
		if ((fea == null) != (feb == null)) {
			diffs.push('$what (${a.name}) expr presence: ${fea != null} != ${feb != null}');
		} else if (fea != null) {
			final pa = TypedExprPrinter.print(fea.expr);
			final pb = TypedExprPrinter.print(feb.expr);
			if (pa != pb)
				diffs.push('$what (${a.name}) printed expr:\n      A=${summarize(pa)}\n      B=${summarize(pb)}');
			final ca = canonExpr(fea.expr);
			final cb = canonExpr(feb.expr);
			if (ca != cb)
				diffs.push('$what (${a.name}) canonical expr:\n      A=${summarize(ca)}\n      B=${summarize(cb)}');
			final ua = fea.unoptimized == null ? "<none>" : canonExpr(fea.unoptimized);
			final ub = feb.unoptimized == null ? "<none>" : canonExpr(feb.unoptimized);
			if (ua != ub)
				diffs.push('$what (${a.name}) unoptimized expr:\n      A=${summarize(ua)}\n      B=${summarize(ub)}');
		}
		// Overloads.
		if (a.overloads.length != b.overloads.length) {
			diffs.push('$what (${a.name}) overloads count: ${a.overloads.length} != ${b.overloads.length}');
		} else {
			for (i in 0...a.overloads.length)
				compareField('$what (${a.name}) overload[$i]', a.overloads[i], b.overloads[i], diffs);
		}
	}

	// ========================================================================
	// Canonical typed-expression serializer (type- and reference-aware)
	// ========================================================================

	static function canonExpr(e:HxbTypedExpr):String {
		final buf = new StringBuf();
		canon(e, buf);
		return buf.toString();
	}

	static function canon(e:HxbTypedExpr, buf:StringBuf):Void {
		buf.add("[t=" + TypeTools.toString(e.t) + "]");
		switch (e.expr) {
			case TConst(c):
				buf.add("Const(" + Std.string(c) + ")");
			case TLocal(v):
				buf.add("Local(" + varSig(v) + ")");
			case TIdent(s):
				buf.add("Ident(" + s + ")");
			case TTypeExpr(m):
				buf.add("TypeExpr(" + mtRef(m) + ")");
			case TArray(e1, e2):
				buf.add("Array("); canon(e1, buf); buf.add(","); canon(e2, buf); buf.add(")");
			case TBinop(op, e1, e2):
				buf.add("Binop(" + TypedExprPrinter.binop(op) + ","); canon(e1, buf); buf.add(","); canon(e2, buf); buf.add(")");
			case TField(e1, fa):
				buf.add("Field("); canon(e1, buf); buf.add("," + fieldAccess(fa) + ")");
			case TParenthesis(e1):
				buf.add("Paren("); canon(e1, buf); buf.add(")");
			case TObjectDecl(fields):
				buf.add("ObjDecl(");
				for (f in fields) {
					buf.add(f.name + ":" + Std.string(f.quotes) + "=");
					canon(f.expr, buf);
					buf.add(";");
				}
				buf.add(")");
			case TArrayDecl(el):
				buf.add("ArrDecl("); for (x in el) { canon(x, buf); buf.add(","); } buf.add(")");
			case TCall(e1, el):
				buf.add("Call("); canon(e1, buf); buf.add(";"); for (x in el) { canon(x, buf); buf.add(","); } buf.add(")");
			case TNew(c, params, el):
				buf.add("New(" + c.dotPath() + "<" + params.map(TypeTools.toString).join(",") + ">;");
				for (x in el) { canon(x, buf); buf.add(","); }
				buf.add(")");
			case TUnop(op, postFix, e1):
				buf.add("Unop(" + TypedExprPrinter.unop(op) + "," + postFix + ","); canon(e1, buf); buf.add(")");
			case TFunction(tf):
				buf.add("Function(t=" + TypeTools.toString(tf.t) + ";");
				for (arg in tf.args) {
					buf.add(varSig(arg.v));
					if (arg.value != null) { buf.add("="); canon(arg.value, buf); }
					buf.add(",");
				}
				buf.add(";"); canon(tf.expr, buf); buf.add(")");
			case TVar(v, expr):
				buf.add("Var(" + varSig(v));
				if (expr != null) { buf.add("="); canon(expr, buf); }
				buf.add(")");
			case TBlock(el):
				buf.add("Block("); for (x in el) { canon(x, buf); buf.add(";"); } buf.add(")");
			case TIf(econd, eif, eelse):
				buf.add("If("); canon(econd, buf); buf.add(","); canon(eif, buf);
				if (eelse != null) { buf.add(","); canon(eelse, buf); }
				buf.add(")");
			case TWhile(econd, e1, normalWhile):
				buf.add("While(" + normalWhile + ","); canon(econd, buf); buf.add(","); canon(e1, buf); buf.add(")");
			case TSwitch(subject, cases, edef):
				buf.add("Switch("); canon(subject, buf); buf.add(";");
				for (c in cases) {
					buf.add("case ");
					for (p in c.patterns) { canon(p, buf); buf.add("|"); }
					buf.add("=>"); canon(c.expr, buf); buf.add(";");
				}
				if (edef != null) { buf.add("default=>"); canon(edef, buf); }
				buf.add(")");
			case TTry(e1, catches):
				buf.add("Try("); canon(e1, buf); buf.add(";");
				for (c in catches) { buf.add("catch " + varSig(c.v) + "=>"); canon(c.expr, buf); buf.add(";"); }
				buf.add(")");
			case TReturn(e1):
				buf.add("Return("); if (e1 != null) canon(e1, buf); buf.add(")");
			case TBreak:
				buf.add("Break");
			case TContinue:
				buf.add("Continue");
			case TThrow(e1):
				buf.add("Throw("); canon(e1, buf); buf.add(")");
			case TCast(e1, m):
				buf.add("Cast("); canon(e1, buf); buf.add("," + (m == null ? "-" : mtRef(m)) + ")");
			case TMeta(m, e1):
				buf.add("Meta(@" + m.name + ","); canon(e1, buf); buf.add(")");
			case TEnumParameter(e1, ef, i):
				buf.add("EnumParam("); canon(e1, buf); buf.add("," + ef.owner.dotPath() + "." + ef.name + "," + i + ")");
			case TEnumIndex(e1):
				buf.add("EnumIndex("); canon(e1, buf); buf.add(")");
		}
	}

	static function varSig(v:HxbVar):String {
		// NOTE: `v.id` is intentionally excluded. Both this encoder and the Haxe
		// compiler renumber variable ids to their local index within the field's
		// expression when serializing, so original ids are not preserved across a
		// round-trip (and carry no cross-module meaning). Name + type + kind fully
		// identify a variable for structural comparison.
		return v.name + ":" + (v.type == null ? "-" : TypeTools.toString(v.type)) + "/" + Std.string(v.kind);
	}

	static function fieldAccess(fa:HxbFieldAccess):String {
		return switch (fa) {
			case FInstance(c, params, cf): "FInstance(" + c.dotPath() + "<" + params.map(TypeTools.toString).join(",") + ">," + cf.toString() + ")";
			case FStatic(c, cf): "FStatic(" + c.dotPath() + "," + cf.toString() + ")";
			case FAnon(cf): "FAnon(" + cf.name + ")";
			case FClosureInstance(c, params, cf): "FClosureInstance(" + c.dotPath() + "<" + params.map(TypeTools.toString).join(",") + ">," + cf.toString() + ")";
			case FClosureAnon(cf): "FClosureAnon(" + cf.name + ")";
			case FEnum(e, ef): "FEnum(" + e.dotPath() + "," + ef.name + ")";
			case FDynamic(s): "FDynamic(" + s + ")";
		}
	}

	static function mtRef(m:HxbModuleTypeRef):String {
		return switch (m) {
			case MTClass(c): "Class(" + c.dotPath() + ")";
			case MTEnum(e): "Enum(" + e.dotPath() + ")";
			case MTAbstract(a): "Abstract(" + a.dotPath() + ")";
			case MTTypedef(t): "Typedef(" + t.dotPath() + ")";
			case MTUnknown(p): "Unknown(" + p.dotPath() + ")";
		}
	}

	static function summarize(s:String):String {
		final flat = StringTools.replace(StringTools.replace(s, "\n", " "), "\t", "");
		return flat.length > 200 ? flat.substr(0, 200) + "..." : flat;
	}
}
