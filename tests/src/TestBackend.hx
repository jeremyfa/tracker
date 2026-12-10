package;

import tracker.Backend;
import tracker.Owner;

/**
 * A backend that keeps everything in memory and has no clock of its own:
 * time only passes when a test calls `advance()`.
 */
class TestBackend implements Backend {

    /** What `saveString` and `appendString` wrote, by key. */
    public var storage:Map<String,String> = new Map();

    /** Every write, in order: `save <key>` or `append <key>`. */
    public var writes:Array<String> = [];

    public var warnings:Array<String> = [];

    public var errors:Array<String> = [];

    /** Where the backup files of sys targets go, or null for none. */
    public var storageDir:Null<String> = null;

    var timers:Array<{ owner:Owner, seconds:Float, elapsed:Float, callback:Void->Void, repeat:Bool, active:Bool }> = [];

    var immediates:Array<Void->Void> = [];

    var flushing = false;

    public function new() {}

    /** Lets `seconds` pass, in steps small enough to fire each timer when it is due. */
    public function advance(seconds:Float):Void {

        final step = 0.25;
        var remaining = seconds;
        while (remaining > 0.0001) {
            final dt = remaining < step ? remaining : step;
            remaining -= dt;
            for (timer in timers.copy()) {
                if (!timer.active) continue;
                if (timer.owner != null && timer.owner.destroyed) {
                    timer.active = false;
                    continue;
                }
                timer.elapsed += dt;
                if (timer.elapsed >= timer.seconds - 0.0001) {
                    timer.elapsed = 0;
                    if (!timer.repeat) timer.active = false;
                    timer.callback();
                }
            }
            timers = timers.filter(timer -> timer.active);
        }

    }

    public function onceImmediate(handleImmediate:Void->Void):Void {

        immediates.push(handleImmediate);
        if (flushing) return;
        flushing = true;
        while (immediates.length > 0) {
            final callback = immediates.shift();
            callback();
        }
        flushing = false;

    }

    public function readString(key:String):String {

        return storage.get(key);

    }

    public function saveString(key:String, str:String):Bool {

        writes.push('save $key');
        storage.set(key, str);
        return true;

    }

    public function appendString(key:String, str:String):Bool {

        writes.push('append $key');
        final existing = storage.get(key);
        storage.set(key, existing != null ? existing + str : str);
        return true;

    }

    public function warning(message:Dynamic, ?pos:haxe.PosInfos):Void {

        warnings.push(Std.string(message));

    }

    public function error(error:Dynamic, ?pos:haxe.PosInfos):Void {

        errors.push(Std.string(error));

    }

    public function success(message:Dynamic, ?pos:haxe.PosInfos):Void {}

    public function runInBackground(callback:Void->Void):Void {

        callback();

    }

    public function runInMain(callback:Void->Void):Void {

        callback();

    }

    public function interval(owner:Owner, seconds:Float, callback:Void->Void):Void->Void {

        final timer = { owner: owner, seconds: seconds, elapsed: 0.0, callback: callback, repeat: true, active: true };
        timers.push(timer);
        return () -> timer.active = false;

    }

    public function delay(owner:Owner, seconds:Float, callback:Void->Void):Void->Void {

        final timer = { owner: owner, seconds: seconds, elapsed: 0.0, callback: callback, repeat: false, active: true };
        timers.push(timer);
        return () -> timer.active = false;

    }

    public function storageDirectory():Null<String> {

        return storageDir;

    }

    public function pathJoin(paths:Array<String>):String {

        return paths.join('/');

    }

}
