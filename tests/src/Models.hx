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
