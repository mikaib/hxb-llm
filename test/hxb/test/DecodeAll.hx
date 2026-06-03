package hxb.test;

import hxb.*;
import hxb.Ast;
import hxb.Typed;
import hxb.HxbType;
import hxb.HxbClassField;
import hxb.HxbModuleType;
import hxb.HxbModule;

/**
	Acceptance test for `hxb.read.ModuleDecoder`.

	Loads the real Haxe-generated archive at `_fixtures/main.hxb`, decodes every
	module, fully walks each type/field (forcing the eager decode of every typed
	expression), and tallies counts. Any module that throws is reported with its
	stack and counted as a failure.

	Exits 0 (printing the OK line) only if all 64 modules decode cleanly.
**/
class DecodeAll {
	static var modulesOk = 0;
	static var modulesFailed = 0;
	static var nTypes = 0;
	static var nClasses = 0;
	static var nEnums = 0;
	static var nAbstracts = 0;
	static var nTypedefs = 0;
	static var nFields = 0;
	static var nMeta = 0;
	static var nTexprNodes = 0;
	static var nUexprNodes = 0;

	static function main():Void {
		final path = "/Users/dion/Documents/mik.aibaldingtest/_fixtures/main.hxb";
		final archive = HxbArchive.load(path);
		final refs = archive.modules();

		Sys.println('Loaded ${refs.length} modules from $path');

		for (ref in refs) {
			try {
				final m = archive.decode(ref);
				walkModule(m);
				modulesOk++;
			} catch (e:haxe.Exception) {
				modulesFailed++;
				Sys.println('FAILED: ${ref.dotPath()} (${ref.entryPath})');
				Sys.println('  ${e.message}');
				Sys.println(haxe.CallStack.toString(e.stack));
			}
		}

		Sys.println("");
		Sys.println("=== Decode summary ===");
		Sys.println('Modules OK:        $modulesOk');
		Sys.println('Modules FAILED:    $modulesFailed');
		Sys.println('Types:             $nTypes (class=$nClasses enum=$nEnums abstract=$nAbstracts typedef=$nTypedefs)');
		Sys.println('Fields:            $nFields');
		Sys.println('Metadata entries:  $nMeta');
		Sys.println('Typed-expr nodes:  $nTexprNodes');
		Sys.println('Untyped-expr nodes:$nUexprNodes');
		Sys.println("");

		if (modulesFailed > 0) {
			Sys.println('${modulesFailed} module(s) failed to decode.');
			Sys.exit(1);
		}
		Sys.println("ALL 64 MODULES DECODED OK");
		Sys.exit(0);
	}

	// --- Walkers ------------------------------------------------------------

	static function walkModule(m:HxbModule):Void {
		for (e in m.imports) {}
		for (a in m.anons)
			walkAnon(a);
		for (t in m.types) {
			nTypes++;
			switch (t) {
				case MClass(c): nClasses++; walkClass(c);
				case MEnum(e): nEnums++; walkEnum(e);
				case MAbstract(a): nAbstracts++; walkAbstract(a);
				case MTypedef(td): nTypedefs++; walkTypedef(td);
			}
		}
	}

	static function walkAnon(a:HxbAnon):Void {
		switch (a.status) {
			case AExtend(types): for (t in types) walkType(t);
			case _:
		}
		for (f in a.fields)
			walkField(f);
	}

	static function walkClass(c:HxbClass):Void {
		countMeta(c.meta);
		for (p in c.params)
			walkTypeParam(p);
		switch (c.kind) {
			case KExpr(e): walkUexpr(e);
			case KGenericInstance(_, params): for (t in params) walkType(t);
			case KGenericBuild(fields): for (f in fields) walkAstField(f);
			case _:
		}
		if (c.superClass != null)
			for (t in c.superClass.params) walkType(t);
		for (rel in c.interfaces)
			for (t in rel.params) walkType(t);
		if (c.dynamicType != null) walkType(c.dynamicType);
		if (c.arrayAccess != null) walkType(c.arrayAccess);
		if (c.constructor != null) walkField(c.constructor);
		if (c.init != null) walkField(c.init);
		for (f in c.fields) walkField(f);
		for (f in c.statics) walkField(f);
	}

	static function walkEnum(e:HxbEnum):Void {
		countMeta(e.meta);
		for (p in e.params)
			walkTypeParam(p);
		for (ef in e.constructors) {
			countMeta(ef.meta);
			walkType(ef.type);
			for (p in ef.params)
				walkTypeParam(p);
		}
	}

	static function walkAbstract(a:HxbAbstract):Void {
		countMeta(a.meta);
		for (p in a.params)
			walkTypeParam(p);
		walkType(a.underlyingThis);
		for (t in a.from) walkType(t);
		for (t in a.to) walkType(t);
	}

	static function walkTypedef(td:HxbTypedef):Void {
		countMeta(td.meta);
		for (p in td.params)
			walkTypeParam(p);
		walkType(td.type);
	}

	static function walkTypeParam(p:HxbTypeParam):Void {
		countMeta(p.meta);
		for (t in p.constraints) walkType(t);
		if (p.def != null) walkType(p.def);
	}

	static function walkField(f:HxbClassField):Void {
		nFields++;
		countMeta(f.meta);
		walkType(f.type);
		for (p in f.params)
			walkTypeParam(p);
		if (f.expr != null) {
			walkTexpr(f.expr.expr);
			if (f.expr.unoptimized != null)
				walkTexpr(f.expr.unoptimized);
		}
		for (o in f.overloads)
			walkField(o);
	}

	static function countMeta(meta:Array<HxbMetaEntry>):Void {
		for (m in meta) {
			nMeta++;
			for (e in m.params)
				walkUexpr(e);
		}
	}

	// --- Type walker (touches every node; no counting needed) ---------------

	static function walkType(t:HxbType):Void {
		switch (t) {
			case TDynamic(inner): walkType(inner);
			case TExprType(e): walkUexpr(e);
			case TFun(args, ret):
				for (a in args) walkType(a.t);
				walkType(ret);
			case TInst(_, params) | TEnum(_, params) | TType(_, params) | TAbstract(_, params):
				for (p in params) walkType(p);
			case TAnon(anon): walkAnon(anon);
			case _:
		}
	}

	// --- Typed-expr walker (counts every node) -------------------------------

	static function walkTexpr(e:HxbTypedExpr):Void {
		nTexprNodes++;
		walkType(e.t);
		switch (e.expr) {
			case TConst(_) | TLocal(_) | TBreak | TContinue | TIdent(_) | TTypeExpr(_):
			case TArray(e1, e2): walkTexpr(e1); walkTexpr(e2);
			case TBinop(_, e1, e2): walkTexpr(e1); walkTexpr(e2);
			case TField(e1, fa):
				walkTexpr(e1);
				switch (fa) {
					case FInstance(_, params, _) | FClosureInstance(_, params, _): for (p in params) walkType(p);
					case _:
				}
			case TParenthesis(e1): walkTexpr(e1);
			case TObjectDecl(fields): for (f in fields) walkTexpr(f.expr);
			case TArrayDecl(el): for (x in el) walkTexpr(x);
			case TCall(e1, el): walkTexpr(e1); for (x in el) walkTexpr(x);
			case TNew(_, params, el): for (p in params) walkType(p); for (x in el) walkTexpr(x);
			case TUnop(_, _, e1): walkTexpr(e1);
			case TFunction(tfunc):
				for (a in tfunc.args) {
					if (a.v.type != null) walkType(a.v.type);
					if (a.value != null) walkTexpr(a.value);
				}
				walkType(tfunc.t);
				walkTexpr(tfunc.expr);
			case TVar(v, expr):
				if (v.type != null) walkType(v.type);
				if (v.extra != null && v.extra.expr != null) walkTexpr(v.extra.expr);
				if (expr != null) walkTexpr(expr);
			case TBlock(el): for (x in el) walkTexpr(x);
			case TIf(c, eif, eelse): walkTexpr(c); walkTexpr(eif); if (eelse != null) walkTexpr(eelse);
			case TWhile(c, body, _): walkTexpr(c); walkTexpr(body);
			case TSwitch(subj, cases, edef):
				walkTexpr(subj);
				for (cs in cases) {
					for (p in cs.patterns) walkTexpr(p);
					walkTexpr(cs.expr);
				}
				if (edef != null) walkTexpr(edef);
			case TTry(e1, catches):
				walkTexpr(e1);
				for (c in catches) {
					if (c.v.type != null) walkType(c.v.type);
					walkTexpr(c.expr);
				}
			case TReturn(e1): if (e1 != null) walkTexpr(e1);
			case TThrow(e1): walkTexpr(e1);
			case TCast(e1, _): walkTexpr(e1);
			case TMeta(_, e1): walkTexpr(e1);
			case TEnumParameter(e1, _, _): walkTexpr(e1);
			case TEnumIndex(e1): walkTexpr(e1);
		}
	}

	// --- Untyped-expr walker (counts every node) -----------------------------

	static function walkUexpr(e:HxbExpr):Void {
		nUexprNodes++;
		switch (e.expr) {
			case EConst(_) | EBreak | EContinue:
			case EArray(e1, e2): walkUexpr(e1); walkUexpr(e2);
			case EBinop(_, e1, e2): walkUexpr(e1); walkUexpr(e2);
			case EField(e1, _, _): walkUexpr(e1);
			case EParenthesis(e1): walkUexpr(e1);
			case EObjectDecl(fields): for (f in fields) walkUexpr(f.expr);
			case EArrayDecl(values): for (x in values) walkUexpr(x);
			case ECall(e1, params): walkUexpr(e1); for (x in params) walkUexpr(x);
			case ENew(_, params): for (x in params) walkUexpr(x);
			case EUnop(_, _, e1): walkUexpr(e1);
			case EVars(vars):
				for (v in vars) {
					countMeta(v.meta);
					if (v.expr != null) walkUexpr(v.expr);
				}
			case EFunction(_, f): walkFunc(f);
			case EBlock(exprs): for (x in exprs) walkUexpr(x);
			case EFor(it, body): walkUexpr(it); walkUexpr(body);
			case EIf(c, eif, eelse): walkUexpr(c); walkUexpr(eif); if (eelse != null) walkUexpr(eelse);
			case EWhile(c, body, _): walkUexpr(c); walkUexpr(body);
			case ESwitch(e1, cases, edef):
				walkUexpr(e1);
				for (cs in cases) {
					for (v in cs.values) walkUexpr(v);
					if (cs.guard != null) walkUexpr(cs.guard);
					if (cs.expr != null) walkUexpr(cs.expr);
				}
				if (edef != null && edef.expr != null) walkUexpr(edef.expr);
			case ETry(e1, catches):
				walkUexpr(e1);
				for (c in catches) walkUexpr(c.expr);
			case EReturn(e1): if (e1 != null) walkUexpr(e1);
			case EUntyped(e1): walkUexpr(e1);
			case EThrow(e1): walkUexpr(e1);
			case ECast(e1, _): walkUexpr(e1);
			case EIs(e1, _): walkUexpr(e1);
			case EDisplay(e1, _): walkUexpr(e1);
			case ETernary(c, eif, eelse): walkUexpr(c); walkUexpr(eif); walkUexpr(eelse);
			case ECheckType(e1, _): walkUexpr(e1);
			case EMeta(entry, e1):
				nMeta++;
				for (x in entry.params) walkUexpr(x);
				walkUexpr(e1);
		}
	}

	static function walkFunc(f:HxbFunction):Void {
		for (a in f.args) {
			countMeta(a.meta);
			if (a.value != null) walkUexpr(a.value);
		}
		if (f.expr != null) walkUexpr(f.expr);
	}

	static function walkAstField(f:HxbAstField):Void {
		countMeta(f.meta);
		switch (f.kind) {
			case FVar(_, e): if (e != null) walkUexpr(e);
			case FFun(fn): walkFunc(fn);
			case FProp(_, _, _, e): if (e != null) walkUexpr(e);
		}
	}
}
