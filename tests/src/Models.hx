package;

import tracker.Model;

enum Kind {
    WARRIOR;
    MAGE;
}

/** A model with a field of each kind the serializer knows. */
class Hero extends Model {

    @serialize public var name:String = null;

    @serialize public var level:Int = 0;

    @serialize public var ratio:Float = 0;

    @serialize public var alive:Bool = false;

    @serialize public var kind:Kind = WARRIOR;

    @serialize public var tags:Array<String> = [];

    @serialize public var scores:Array<Int> = [];

    @serialize public var frozen:haxe.ds.ReadOnlyArray<Int> = [];

    @serialize public var weights:Array<Float> = [];

    @serialize public var flags:Array<Bool> = [];

    @serialize public var byName:Map<String,Int> = new Map();

    @serialize public var byNumber:Map<Int,String> = new Map();

    @serialize public var weapon:Weapon = null;

    @serialize public var spare:Weapon = null;

    @serialize public var friends:Array<Hero> = [];

    @serialize public var mentor:Hero = null;

    /** Not serialized. */
    public var note:String = null;

}

class Weapon extends Model {

    @serialize public var label:String = null;

    @serialize public var damage:Int = 0;

    @serialize public var owner:Hero = null;

}

/** A list of numbers under a name of its own. */
abstract Points(Array<Float>) from Array<Float> to Array<Float> {}

/** A number under a name of its own. */
enum abstract Tint(Int) from Int to Int {
    var RED = 1;
    var BLUE = 2;
}

/** A model whose arrays are, or are not, arrays of plain values. */
class Track extends Model {

    @serialize public var points:Points = [];

    @serialize public var ids:haxe.ds.ReadOnlyArray<String> = [];

    @serialize public var tints:Array<Tint> = [];

    @observe @serialize public var laps:Array<Int> = [];

    @serialize public var kinds:Array<Kind> = [];

    @serialize public var rows:Array<Array<Int>> = [];

    @serialize public var gaps:Array<Null<Int>> = [];

    @serialize public var crew:Array<Weapon> = [];

    @serialize public var loose:Array<Dynamic> = [];

    @serialize public var any:Array<Any> = [];

}

/** What has a title. An observed field is a property with a getter and a setter: an interface names it that way. */
interface Titled {

    var title(get, set):String;

}

/**
 * A model whose serialized field is the one an interface asks for. It
 * has to compile in a build, and to be typed the way an editor types it
 * for its completion (`-D completion`), where the fields are simpler.
 */
class Chapter extends Model implements Titled {

    @serialize public var title:String = null;

}

