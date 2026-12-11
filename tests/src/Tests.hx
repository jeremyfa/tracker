package;

import Models;
import tracker.Model;
import tracker.SaveModel;
import tracker.SerializeChangeset;
import tracker.SerializeModel;
import tracker.Tracker;
import tracker.Utils;

/**
 * Tests of the serialization and of the save of models.
 *
 * No dependency: each test is a function that calls `check`, and the
 * program ends with a line `N checks, M failed` and an exit code.
 */
class Tests {

    static var checks = 0;

    static var failures = 0;

    static var current = '';

    static var backend:TestBackend;

    static function main() {

        run('round trip of every kind of field', roundTrip);
        run('arrays of plain values are copied at once and written as before', plainArrays);
        run('shared references and cycles', sharedAndCycles);
        run('an append holds the models that changed, and only them', appendHoldsChanges);
        run('a new model is appended with the one that holds it', appendNewModel);
        run('appends then a load give the state of the models', appendsThenLoad);
        run('a compaction gives what a new serializer gives', compactionIsAFreshStart);
        run('a compaction forgets the models that are not held anymore', compactionForgets);
        run('compaction only happens after an append', compactionTiming);
        run('decoding: records, order and what is ignored', decoding);
        run('decoding: a save cut in the middle of a record', decodingTruncated);
        run('decoding: same result as the loop that copied the rest of the text', decodingSameAsBefore);
        run('save: files written by an append and by a compaction', saveWrites);
        run('save: load from a key', saveThenLoad);
        run('save: falls back on the second id and reports a missing save', saveFallbacks);
        #if (sys && !no_filesystem)
        run('save: backup files of sys targets', saveBackups);
        #end
        run('reference saves still load', referenceSaves);

        Sys.println('$checks checks, $failures failed');
        Sys.exit(failures == 0 ? 0 : 1);

    }

/// Tests

    static function plainArrays():Void {

        // What the macro tells of each field: only an array of numbers, booleans or strings is copied at once
        final marked = new Map<String,Bool>();
        for (type in ([Track, Hero] : Array<Class<Dynamic>>)) {
            final meta = haxe.rtti.Meta.getFields(type);
            for (name in Reflect.fields(meta)) {
                if (!Reflect.hasField(Reflect.field(meta, name), 'serializePlain')) continue;
                var plain = name;
                if (StringTools.startsWith(plain, 'unobserved')) plain = plain.charAt(10).toLowerCase() + plain.substr(11);
                marked.set(plain, true);
            }
        }
        for (name in ['points', 'ids', 'tints', 'laps', 'tags', 'scores', 'frozen', 'weights', 'flags']) check('$name is copied at once', marked.exists(name));
        for (name in ['kinds', 'rows', 'gaps', 'crew', 'loose', 'any', 'friends', 'byName', 'weapon', 'level', 'name']) check('$name is not', !marked.exists(name));

        final track = new Track();
        track.points = [0.5, -2, 1e10];
        track.ids = ['a', 'b "quoted"', ''];
        track.tints = [RED, BLUE];
        track.laps = [3, 2, 1];
        track.kinds = [MAGE, WARRIOR];
        track.rows = [[1, 2], [], [3]];
        track.gaps = [1, null, 3];
        final crew = new Weapon();
        crew.label = 'Oar';
        track.crew = [crew];
        // An array that may hold anything is looked at item by item, whatever it holds today
        track.loose = [1, 2, crew];
        track.any = [1, 'two', 3.5];
        final data = fullData(track);

        final loaded = new Track();
        check('loads', SerializeModel.loadFromData(loaded, data));
        final points:Array<Float> = loaded.points;
        check('points', points.join(',') == [0.5, -2, 1e10].join(','));
        check('ids', loaded.ids.join('|') == 'a|b "quoted"|');
        check('tints', loaded.tints.length == 2 && loaded.tints[0] == RED && loaded.tints[1] == BLUE);
        check('laps', loaded.laps.join(',') == '3,2,1');
        check('kinds', loaded.kinds.length == 2 && loaded.kinds[0] == MAGE);
        check('rows', loaded.rows.length == 3 && loaded.rows[0].join(',') == '1,2' && loaded.rows[2].join(',') == '3');
        check('gaps', loaded.gaps.length == 3 && loaded.gaps[1] == null && loaded.gaps[2] == 3);
        check('crew', loaded.crew.length == 1 && loaded.crew[0].label == 'Oar');
        check('loose', loaded.loose.length == 3 && loaded.loose[0] == 1 && Std.isOfType(loaded.loose[2], Weapon) && loaded.loose[2] == loaded.crew[0]);
        check('any', loaded.any.length == 3 && loaded.any[1] == 'two' && loaded.any[2] == 3.5);

        // The text is the one the items written one by one gave: an array of three numbers
        check('written as an array of its items', data.indexOf('ai3i2i1h') != -1);

    }

    static function roundTrip():Void {

        final hero = sampleHero();
        final data = fullData(hero);

        final loaded = new Hero();
        check('loads', SerializeModel.loadFromData(loaded, data));
        same('state', dump(loaded), dump(hero));
        check('name', loaded.name == 'Ada');
        check('level', loaded.level == 12);
        check('ratio', loaded.ratio == 0.25);
        check('alive', loaded.alive == true);
        check('kind', loaded.kind == MAGE);
        check('tags', loaded.tags.join(',') == 'a,b,c');
        check('scores', loaded.scores.join(',') == '3,-2,0,70000');
        check('frozen', loaded.frozen.join(',') == '1,2,3');
        check('weights', loaded.weights.join(',') == [0.5, -1.25, 3].join(','));
        check('flags', loaded.flags.join(',') == 'true,false,true');
        check('byName', loaded.byName.get('one') == 1 && loaded.byName.get('two') == 2);
        check('byNumber', loaded.byNumber.get(7) == 'seven' && loaded.byNumber.get(-3) == 'minus three');
        check('weapon', loaded.weapon != null && loaded.weapon.label == 'Staff' && loaded.weapon.damage == 9);
        check('note is not serialized', loaded.note == null);
        check('ids are kept', loaded.weapon._serializeId == hero.weapon._serializeId);

        // The same data loads twice the same way
        final again = new Hero();
        SerializeModel.loadFromData(again, data);
        same('second load', dump(again), dump(hero));

        // Null and empty values
        final empty = new Hero();
        empty.tags = null;
        empty.byName = null;
        final loadedEmpty = new Hero();
        loadedEmpty.name = 'to be replaced';
        SerializeModel.loadFromData(loadedEmpty, fullData(empty));
        same('empty', dump(loadedEmpty), dump(empty));

        check('no data', SerializeModel.loadFromData(new Hero(), null) == false);

    }

    static function sharedAndCycles():Void {

        final hero = sampleHero();
        final friend = new Hero();
        friend.name = 'Bob';
        friend.mentor = hero;
        friend.weapon = hero.weapon;
        hero.friends = [friend, friend];
        hero.spare = hero.weapon;
        hero.weapon.owner = hero;
        hero.mentor = hero;

        final loaded = new Hero();
        SerializeModel.loadFromData(loaded, fullData(hero));
        same('state', dump(loaded), dump(hero));
        check('same weapon twice', loaded.weapon == loaded.spare);
        check('same friend twice', loaded.friends[0] == loaded.friends[1]);
        check('cycle to the root', loaded.friends[0].mentor == loaded && loaded.mentor == loaded);
        check('cycle through a child', loaded.weapon.owner == loaded);
        check('shared between two models', loaded.friends[0].weapon == loaded.weapon);

    }

    static function appendHoldsChanges():Void {

        final hero = sampleHero();
        final friend = new Hero();
        friend.name = 'Bob';
        hero.friends = [friend];
        final watch = startWatch(hero);

        check('first changeset is a full one', watch.changesets.length == 1 && !watch.changesets[0].append);

        backend.advance(1);
        check('nothing changed, nothing emitted', watch.changesets.length == 1);

        hero.weapon.damage = 10;
        backend.advance(1);
        check('one append', watch.changesets.length == 2 && watch.changesets[1].append);
        same('only the weapon', appendedIds(watch.changesets[1]).join(','), hero.weapon._serializeId);

        friend.level = 3;
        hero.level = 13;
        backend.advance(1);
        final ids = appendedIds(watch.changesets[2]);
        ids.sort(Reflect.compare);
        final expected = [hero._serializeId, friend._serializeId];
        expected.sort(Reflect.compare);
        same('the two that changed', ids.join(','), expected.join(','));

        // Same value: not a change
        hero.level = 13;
        backend.advance(1);
        check('same value emits nothing', watch.changesets.length == 3);

        // A field that is not serialized
        hero.note = 'hello';
        backend.advance(1);
        check('unserialized field emits nothing', watch.changesets.length == 3);

        // Several changes of a model in the same interval: one entry
        hero.level = 14;
        hero.name = 'Ada L.';
        hero.level = 15;
        backend.advance(1);
        same('one entry for several changes', appendedIds(watch.changesets[3]).join(','), hero._serializeId);

    }

    static function appendNewModel():Void {

        final hero = sampleHero();
        final watch = startWatch(hero);

        final sword = new Weapon();
        sword.label = 'Sword';
        hero.spare = sword;
        backend.advance(1);
        final ids = appendedIds(watch.changesets[1]);
        check('holder and new model', ids.length == 2 && ids.indexOf(hero._serializeId) != -1 && ids.indexOf(sword._serializeId) != -1);

        // The new model is tracked from then on
        sword.damage = 4;
        backend.advance(1);
        same('new model is tracked', appendedIds(watch.changesets[2]).join(','), sword._serializeId);

        // An array replaced by one that holds a new model
        final friend = new Hero();
        friend.name = 'Cy';
        hero.friends = [friend];
        backend.advance(1);
        final ids2 = appendedIds(watch.changesets[3]);
        check('array with a new model', ids2.length == 2 && ids2.indexOf(friend._serializeId) != -1);

    }

    static function appendsThenLoad():Void {

        final hero = sampleHero();
        final watch = startWatch(hero);

        for (i in 0...25) {
            hero.level = 100 + i;
            hero.scores = [i, i * 2];
            if (i % 5 == 0) {
                final friend = new Hero();
                friend.name = 'F$i';
                hero.friends = hero.friends.concat([friend]);
            }
            if (i % 7 == 0) hero.weapon.damage = i;
            if (i == 20) hero.friends = [hero.friends[0]];
            backend.advance(1);
        }

        final loaded = new Hero();
        check('loads', SerializeModel.loadFromData(loaded, watch.stored()));
        same('state after 25 appends', dump(loaded), dump(hero));

    }

    static function compactionIsAFreshStart():Void {

        final hero = sampleHero();
        final watch = startWatch(hero);
        hero.level = 50;
        final friend = new Hero();
        friend.name = 'Bob';
        hero.friends = [friend];
        backend.advance(1);
        friend.level = 2;
        backend.advance(1);

        var compacted:String = null;
        watch.serializer.compact(data -> compacted = data);
        check('compaction emits a full changeset', !watch.changesets[watch.changesets.length - 1].append);
        same('callback gets the emitted data', compacted, watch.changesets[watch.changesets.length - 1].data);

        final fromCompaction = new Hero();
        SerializeModel.loadFromData(fromCompaction, Utils.encodeChangesetData(compacted));
        same('state from the compaction', dump(fromCompaction), dump(hero));

        final decodedCompaction = Utils.decodeChangesetData(Utils.encodeChangesetData(compacted));
        final decodedFresh = Utils.decodeChangesetData(fullData(hero));
        same('same models as a new serializer', keys(decodedCompaction.serializedMap).join(','), keys(decodedFresh.serializedMap).join(','));

    }

    static function compactionForgets():Void {

        final hero = sampleHero();
        final friend = new Hero();
        friend.name = 'Bob';
        hero.friends = [friend];
        final oldWeapon = hero.weapon;
        final watch = startWatch(hero);
        watch.serializer.destroyModelOnUntrack = true;

        hero.friends = [];
        hero.weapon = null;
        backend.advance(1);
        check('still known before the compaction', watch.serializer.serializedMap.exists(friend._serializeId));
        check('not destroyed before the compaction', !friend.destroyed);

        watch.serializer.compact();
        check('friend forgotten', !watch.serializer.serializedMap.exists(friend._serializeId));
        check('weapon forgotten', !watch.serializer.serializedMap.exists(oldWeapon._serializeId));
        check('root kept', watch.serializer.serializedMap.exists(hero._serializeId));
        check('forgotten models are destroyed', friend.destroyed && oldWeapon.destroyed);
        check('root is not destroyed', !hero.destroyed);

        // With the option off, they are left alone
        final hero2 = sampleHero();
        final weapon2 = hero2.weapon;
        final watch2 = startWatch(hero2, false);
        hero2.weapon = null;
        backend.advance(1);
        watch2.serializer.compact();
        check('option off: forgotten', !watch2.serializer.serializedMap.exists(weapon2._serializeId));
        check('option off: not destroyed', !weapon2.destroyed);

    }

    static function compactionTiming():Void {

        final hero = sampleHero();
        final watch = startWatch(hero);

        backend.advance(130);
        check('no change, no compaction', watch.changesets.length == 1);

        hero.level = 1;
        backend.advance(1);
        check('append', watch.changesets.length == 2 && watch.changesets[1].append);
        backend.advance(60);
        check('compaction within the interval', watch.changesets.length == 3 && !watch.changesets[2].append);
        backend.advance(130);
        check('no second compaction without a change', watch.changesets.length == 3);

    }

    static function decoding():Void {

        final hero = sampleHero();
        final watch = startWatch(hero);
        hero.level = 1;
        backend.advance(1);
        hero.level = 2;
        backend.advance(1);
        hero.weapon.damage = 77;
        backend.advance(1);

        final raw = watch.stored();
        final decoded = Utils.decodeChangesetData(raw);
        check('root', decoded.serialized.id == hero._serializeId);
        final entry = decoded.serializedMap.get(hero._serializeId);
        check('the last record of a model wins', entry.props.level == 2);
        check('other model', decoded.serializedMap.get(hero.weapon._serializeId).props.damage == 77);
        check('type', entry.type == 'Hero');

        check('empty string', Utils.decodeChangesetData('').serialized == null);
        check('no record', keys(Utils.decodeChangesetData('').serializedMap).length == 0);

        // Record lengths count characters, payloads may hold colons and digits
        final tricky = new Hero();
        tricky.name = '12:34:é:日本:5:';
        tricky.tags = [':', '7:abc'];
        final loaded = new Hero();
        SerializeModel.loadFromData(loaded, fullData(tricky));
        same('colons and wide characters', dump(loaded), dump(tricky));
        same('encode', Utils.encodeChangesetData('abc'), '3:abc');

    }

    static function decodingTruncated():Void {

        final hero = sampleHero();
        final watch = startWatch(hero);
        hero.level = 1;
        backend.advance(1);
        hero.level = 2;
        backend.advance(1);
        final raw = watch.stored();

        // Cut in the last record: what the current code does is kept as the reference
        final cut = raw.substr(0, raw.length - 5);
        var outcome = 'ok';
        try {
            final decoded = Utils.decodeChangesetData(cut);
            outcome = 'level ' + decoded.serializedMap.get(hero._serializeId).props.level;
        }
        catch (e:Dynamic) {
            outcome = 'throws';
        }
        same('cut in the last record', outcome, 'throws');

        // Cut exactly between two records: the complete ones are read
        final first = watch.changesets[0].data;
        final second = watch.changesets[1].data;
        final upToSecond = Utils.encodeChangesetData(first) + Utils.encodeChangesetData(second);
        check('cut between two records', Utils.decodeChangesetData(upToSecond).serializedMap.get(hero._serializeId).props.level == 1);

    }

    static function decodingSameAsBefore():Void {

        var inputs:Array<{name:String, raw:String}> = [];
        inputs.push({name: 'reference save', raw: readFile('golden/hero-1.save')});

        // Many appends, of models that change and of new models
        final hero = sampleHero();
        final watch = startWatch(hero);
        for (i in 0...200) {
            hero.level = i;
            hero.name = 'n:' + i + ':é';
            if (i % 7 == 0) {
                final weapon = new Weapon();
                weapon.label = '3:abc' + i;
                weapon.damage = i;
                hero.spare = weapon;
            }
            backend.advance(1);
        }
        final long = watch.stored();
        check('many records', watch.changesets.length > 100);
        inputs.push({name: 'many appends', raw: long});

        // A short save cut at every length
        final small = sampleHero();
        final smallWatch = startWatch(small);
        small.level = 1;
        backend.advance(1);
        small.weapon.damage = 5;
        backend.advance(1);
        final short = smallWatch.stored();
        var differing = 0;
        var firstDiffering = -1;
        for (length in 0...short.length + 1) {
            if (decodeOutcome(false, short.substr(0, length)) != decodeOutcome(true, short.substr(0, length))) {
                differing++;
                if (firstDiffering == -1) firstDiffering = length;
            }
        }
        same('a short save cut at every length', '$differing differ, first at $firstDiffering', '0 differ, first at -1');

        // The long one cut around the ends of its records
        var cuts = 0;
        var position = 0;
        differing = 0;
        while (position < long.length && cuts < 60) {
            final colon = long.indexOf(':', position);
            final end = colon + 1 + Std.parseInt(long.substring(position, colon));
            for (length in [colon, colon + 1, end - 1, end, end + 1]) {
                if (decodeOutcome(false, long.substr(0, length)) != decodeOutcome(true, long.substr(0, length))) differing++;
            }
            position = end;
            cuts++;
        }
        same('the long save cut around its records', '$differing differ', '0 differ');

        for (text in ['', ':', '5:', 'abc', 'x:abc', '3:abc', '0:', '0:0:', '-1:abc', '3:abc2', ' 3:abc', '99999:abc', '1:a:', '::', 'é:é']) {
            inputs.push({name: 'text "$text"', raw: text});
        }
        for (input in inputs) {
            same(input.name, decodeOutcome(false, input.raw), decodeOutcome(true, input.raw));
        }
        check('the reference save is read', decodeOutcome(false, inputs[0].raw) != 'throws');
        check('the long save is read', decodeOutcome(false, long) != 'throws');

    }

    /** What decoding gives, as a text that two decoders can be compared on. */
    static function decodeOutcome(asBefore:Bool, raw:String):String {

        try {
            final decoded = asBefore ? decodeAsBefore(raw) : Utils.decodeChangesetData(raw);
            final ids = keys(decoded.serializedMap);
            ids.sort(Reflect.compare);
            final parts = [haxe.Serializer.run(decoded.serialized)];
            for (id in ids) parts.push(haxe.Serializer.run(decoded.serializedMap.get(id)));
            return parts.join('\n');
        }
        catch (e:Dynamic) {
            return 'throws';
        }

    }

    /**
     * `Utils.decodeChangesetData` as it was when every record read made a
     * copy of the rest of the text. Kept to compare the two.
     */
    static function decodeAsBefore(rawData:String) {

        var serializedMap:Map<String,{ id:String, type:String, props:Dynamic }> = new Map();
        var rootInfo = null;
        var changesetData:Array<String> = [];

        while (true) {
            var colonIndex = rawData.indexOf(':');
            if (colonIndex == -1) break;

            var len = Std.parseInt(rawData.substr(0, colonIndex));
            var dataPart:String = rawData.substr(colonIndex + 1, len);
            changesetData.push(dataPart);

            rawData = rawData.substr(colonIndex + 1 + len);
        }

        var i = changesetData.length - 1;
        while (i >= 0) {
            var data = changesetData[i];

            if (i == 0) {
                var u = new haxe.Unserializer(data);
                rootInfo = u.unserialize();
                var changesetSerializedMap:Map<String,{ id:String, type:String, props:Dynamic }> = u.unserialize();
                for (item in changesetSerializedMap) {
                    var id = item.id;
                    if (!serializedMap.exists(id)) {
                        serializedMap.set(id, item);
                    }
                }
            }
            else {
                var u = new haxe.Unserializer(data);
                var toAppend:Array<{ id:String, type:String, props:Dynamic }> = u.unserialize();
                for (item in toAppend) {
                    var id = item.id;
                    if (!serializedMap.exists(id)) {
                        serializedMap.set(id, item);
                    }
                }
            }

            i--;
        }

        return {
            serialized: rootInfo,
            serializedMap: serializedMap
        };

    }

    static function saveWrites():Void {

        final hero = sampleHero();
        SaveModel.autoSaveAsKey(hero, 'hero');
        same('compaction writes', backend.writes.join(' / '), 'save save_data_1_hero / save save_id_1_hero / save save_id_2_hero / save save_data_2_hero / save save_id_1_hero / save save_id_2_hero');
        same('both files are the same', backend.storage.get('save_data_1_hero'), backend.storage.get('save_data_2_hero'));
        check('ids point at the second file', backend.storage.get('save_id_1_hero') == '2' && backend.storage.get('save_id_2_hero') == '2');
        check('key is free again', !SaveModel.isBusyKey('hero'));

        backend.writes = [];
        hero.level = 99;
        backend.advance(1);
        same('append writes', backend.writes.join(' / '), 'append save_data_1_hero / save save_id_1_hero / save save_id_2_hero / append save_data_2_hero / save save_id_1_hero / save save_id_2_hero');
        same('both files are the same after an append', backend.storage.get('save_data_1_hero'), backend.storage.get('save_data_2_hero'));

        backend.writes = [];
        hero.level = 100;
        SaveModel.synchronizeAutoSaved();
        check('synchronizeAutoSaved writes at once', backend.writes.length == 6 && backend.writes[0] == 'append save_data_1_hero');

    }

    static function saveThenLoad():Void {

        final hero = sampleHero();
        SaveModel.autoSaveAsKey(hero, 'hero');
        hero.level = 31;
        hero.weapon.label = 'Wand';
        backend.advance(1);
        hero.tags = ['x'];
        backend.advance(1);

        final loaded = new Hero();
        check('loads', SaveModel.loadFromKey(loaded, 'hero'));
        same('state', dump(loaded), dump(hero));

        final created = SaveModel.getSavedOrCreate(Hero, 'hero');
        same('getSavedOrCreate', dump(created), dump(hero));

        backend.advance(60);
        final afterCompaction = new Hero();
        SaveModel.loadFromKey(afterCompaction, 'hero');
        same('state after the compaction', dump(afterCompaction), dump(hero));

    }

    static function saveFallbacks():Void {

        final hero = sampleHero();
        SaveModel.autoSaveAsKey(hero, 'hero');
        hero.level = 5;
        backend.advance(1);

        backend.storage.remove('save_id_1_hero');
        final fromSecondId = new Hero();
        check('second id', SaveModel.loadFromKey(fromSecondId, 'hero'));
        same('state from the second id', dump(fromSecondId), dump(hero));

        backend.storage.set('save_id_1_hero', 'garbage');
        final fromGarbage = new Hero();
        check('unreadable first id', SaveModel.loadFromKey(fromGarbage, 'hero'));

        backend.storage.set('save_id_1_hero', '1');
        final fromFirst = new Hero();
        check('first file', SaveModel.loadFromKey(fromFirst, 'hero'));
        same('state from the first file', dump(fromFirst), dump(hero));

        backend.warnings = [];
        check('no save', SaveModel.loadFromKey(new Hero(), 'nothing here') == false);
        check('no save warns', backend.warnings.length == 1);
        backend.warnings = [];
        check('no save, muted', SaveModel.loadFromKey(new Hero(), 'nothing here', true) == false && backend.warnings.length == 0);

        backend.storage.remove('save_data_1_hero');
        backend.warnings = [];
        check('missing data file', SaveModel.loadFromKey(new Hero(), 'hero') == false);
        check('missing data file warns', backend.warnings.length == 1);

    }

    #if (sys && !no_filesystem)
    static function saveBackups():Void {

        final dir = 'out/storage';
        if (!sys.FileSystem.exists('out')) sys.FileSystem.createDirectory('out');
        if (!sys.FileSystem.exists(dir)) sys.FileSystem.createDirectory(dir);
        final hash = haxe.crypto.Md5.encode('backup ~ hero');
        final backup1 = '$dir/backup_1_$hash';
        final backup2 = '$dir/backup_2_$hash';
        if (sys.FileSystem.exists(backup1)) sys.FileSystem.deleteFile(backup1);
        if (sys.FileSystem.exists(backup2)) sys.FileSystem.deleteFile(backup2);
        backend.storageDir = dir;

        final hero = sampleHero();
        SaveModel.autoSaveAsKey(hero, 'hero');
        check('two backup files', sys.FileSystem.exists(backup1) && sys.FileSystem.exists(backup2));
        same('backups are the same', sys.io.File.getContent(backup1), sys.io.File.getContent(backup2));
        same('a backup is the hashed save', SaveModel.decodeHashedString(sys.io.File.getContent(backup1)), backend.storage.get('save_data_1_hero'));

        // Appends do not touch the backups: they hold the last compaction
        final before = sys.io.File.getContent(backup1);
        hero.level = 77;
        backend.advance(1);
        same('appends leave the backups', sys.io.File.getContent(backup1), before);

        // Nothing left in the storage: the first backup is used
        final atCompaction = new Hero();
        SerializeModel.loadFromData(atCompaction, SaveModel.decodeHashedString(before));
        backend.storage = new Map();
        final fromBackup = new Hero();
        check('loads from the backup', SaveModel.loadFromKey(fromBackup, 'hero', true));
        same('state of the last compaction', dump(fromBackup), dump(atCompaction));

        // A damaged first backup: the second one is used
        sys.io.File.saveContent(backup1, before.substr(0, before.length - 3));
        backend.errors = [];
        final fromSecond = new Hero();
        check('loads from the second backup', SaveModel.loadFromKey(fromSecond, 'hero', true));
        same('state from the second backup', dump(fromSecond), dump(atCompaction));
        check('the damaged backup is reported', backend.errors.length == 1);

        same('hashed string', SaveModel.decodeHashedString(SaveModel.encodeHashedString('abc')), 'abc');

    }
    #end

    static function referenceSaves():Void {

        final path = 'golden/hero-1.save';
        #if (sys && write_reference)
        {
            final hero = referenceHero();
            final watch = startWatch(hero);
            hero.level = 13;
            hero.friends[0].name = 'Bobby';
            backend.advance(1);
            final sword = new Weapon();
            sword.label = 'Sword';
            sword.damage = 4;
            hero.spare = sword;
            hero.scores = [9, 8, 7];
            backend.advance(1);
            sys.io.File.saveContent(path, watch.stored());
        }
        #end
        final expected = referenceHero();
        expected.level = 13;
        expected.friends[0].name = 'Bobby';
        final sword = new Weapon();
        sword.label = 'Sword';
        sword.damage = 4;
        expected.spare = sword;
        expected.scores = [9, 8, 7];

        final loaded = new Hero();
        check('reference save loads', SerializeModel.loadFromData(loaded, readFile(path)));
        same('reference save state', dump(loaded), dump(expected));

    }

/// Helpers

    static function sampleHero():Hero {

        final hero = new Hero();
        hero.name = 'Ada';
        hero.level = 12;
        hero.ratio = 0.25;
        hero.alive = true;
        hero.kind = MAGE;
        hero.tags = ['a', 'b', 'c'];
        hero.scores = [3, -2, 0, 70000];
        hero.frozen = [1, 2, 3];
        hero.weights = [0.5, -1.25, 3];
        hero.flags = [true, false, true];
        hero.byName = ['one' => 1, 'two' => 2];
        hero.byNumber = [7 => 'seven', -3 => 'minus three'];
        hero.note = 'not saved';
        final weapon = new Weapon();
        weapon.label = 'Staff';
        weapon.damage = 9;
        hero.weapon = weapon;
        return hero;

    }

    static function referenceHero():Hero {

        final hero = sampleHero();
        hero.note = null;
        final friend = new Hero();
        friend.name = 'Bob';
        friend.mentor = hero;
        friend.weapon = hero.weapon;
        hero.friends = [friend];
        hero.weapon.owner = hero;
        return hero;

    }

    static function readFile(path:String):String {

        #if sys
        return sys.io.File.getContent(path);
        #else
        return js.node.Fs.readFileSync(path, 'utf8');
        #end

    }

    /** The data a new serializer gives for this model, as a save holds it. */
    static function fullData(model:Model):String {

        final serializer = new SerializeModel();
        serializer.checkInterval = 0;
        serializer.compactInterval = 0;
        serializer.destroyModelOnUntrack = false;
        @:privateAccess serializer.entity = model;
        var result:String = null;
        serializer.compact(data -> result = data);
        serializer.destroy();
        return Utils.encodeChangesetData(result);

    }

    /** Attaches a serializer to a model and keeps what it emits. */
    static function startWatch(model:Model, destroyModelOnUntrack:Bool = false):Watch {

        final serializer = new SerializeModel();
        serializer.destroyModelOnUntrack = destroyModelOnUntrack;
        final result = new Watch(serializer);
        serializer.onChangeset(model, changeset -> result.changesets.push(changeset));
        model.serializer = serializer;
        @:privateAccess serializer.entity = model;
        @:privateAccess serializer.bindAsComponent();
        return result;

    }

    static function appendedIds(changeset:SerializeChangeset):Array<String> {

        final entries:Array<{ id:String }> = new haxe.Unserializer(changeset.data).unserialize();
        return [for (entry in entries) entry.id];

    }

    static function keys<T>(map:Map<String,T>):Array<String> {

        final result = [for (key in map.keys()) key];
        result.sort(Reflect.compare);
        return result;

    }

    /**
     * The state of a hero and of everything it holds, as text. Models are
     * numbered in the order they are met, so two trees with other ids but
     * the same shape give the same text.
     */
    static function dump(hero:Hero):String {

        final seen = new Map<String,Int>();
        final out = new StringBuf();
        dumpHero(hero, seen, out);
        return out.toString();

    }

    static function dumpHero(hero:Hero, seen:Map<String,Int>, out:StringBuf):Void {

        if (hero == null) {
            out.add('null');
            return;
        }
        if (seen.exists(hero._serializeId)) {
            out.add('#' + seen.get(hero._serializeId));
            return;
        }
        final index = Lambda.count(seen);
        seen.set(hero._serializeId, index);
        out.add('Hero#$index{name=${hero.name} level=${hero.level} ratio=${hero.ratio} alive=${hero.alive} kind=${hero.kind}');
        out.add(' tags=${hero.tags} scores=${hero.scores} frozen=${hero.frozen} weights=${hero.weights} flags=${hero.flags}');
        out.add(' byName=${dumpStringMap(hero.byName)} byNumber=${dumpIntMap(hero.byNumber)}');
        out.add(' weapon=');
        dumpWeapon(hero.weapon, seen, out);
        out.add(' spare=');
        dumpWeapon(hero.spare, seen, out);
        out.add(' friends=');
        if (hero.friends == null) out.add('null');
        else {
            out.add('[');
            for (friend in hero.friends) {
                dumpHero(friend, seen, out);
                out.add(',');
            }
            out.add(']');
        }
        out.add(' mentor=');
        dumpHero(hero.mentor, seen, out);
        out.add('}');

    }

    static function dumpWeapon(weapon:Weapon, seen:Map<String,Int>, out:StringBuf):Void {

        if (weapon == null) {
            out.add('null');
            return;
        }
        if (seen.exists(weapon._serializeId)) {
            out.add('#' + seen.get(weapon._serializeId));
            return;
        }
        final index = Lambda.count(seen);
        seen.set(weapon._serializeId, index);
        out.add('Weapon#$index{label=${weapon.label} damage=${weapon.damage} owner=');
        dumpHero(weapon.owner, seen, out);
        out.add('}');

    }

    static function dumpStringMap(map:Map<String,Int>):String {

        if (map == null) return 'null';
        final parts = [for (key in map.keys()) key + '=' + map.get(key)];
        parts.sort(Reflect.compare);
        return '{' + parts.join(',') + '}';

    }

    static function dumpIntMap(map:Map<Int,String>):String {

        if (map == null) return 'null';
        final parts = [for (key in map.keys()) key + '=' + map.get(key)];
        parts.sort(Reflect.compare);
        return '{' + parts.join(',') + '}';

    }

    static function run(name:String, test:Void->Void):Void {

        current = name;
        backend = new TestBackend();
        Tracker.backend = backend;
        @:privateAccess SaveModel.busyKeys = [];
        @:privateAccess SaveModel.autoSaveSerializers = [];
        try {
            test();
        }
        catch (e:Dynamic) {
            failures++;
            Sys.println('FAILED $current: uncaught $e' + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
        }

    }

    static function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) {
            failures++;
            Sys.println('FAILED $current: $name');
        }

    }

    static function same(name:String, actual:String, expected:String):Void {

        checks++;
        if (actual != expected) {
            failures++;
            Sys.println('FAILED $current: $name\n    actual:   $actual\n    expected: $expected');
        }

    }

}

/** A serializer and the changesets it emitted. */
class Watch {

    public var serializer:SerializeModel;

    public var changesets:Array<SerializeChangeset> = [];

    public function new(serializer:SerializeModel) {

        this.serializer = serializer;

    }

    /** What a save file holds after these changesets: the last full one and the appends that follow. */
    public function stored():String {

        var result = '';
        for (changeset in changesets) {
            if (!changeset.append) result = '';
            result += Utils.encodeChangesetData(changeset.data);
        }
        return result;

    }

}
