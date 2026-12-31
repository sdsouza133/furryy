import Foundation

/// A moment a pet might say something about.
public enum SpeechKind: Equatable, Sendable {
    case hello
    case welcomeBack(minutesAway: Int)
    case petted
    case chatter(hour: Int)
    case companion(otherName: String)
    case reminder(title: String)
    case reminderDone
    case wokenUp
    case trick(PetActivity)
}

/// The lines pets say by themselves. Short, warm, never nagging.
public enum Phrasebook {
    /// `pick` chooses an index below the given count; inject it to make tests deterministic.
    public static func line(
        for kind: SpeechKind,
        pet: Pet,
        pick: (Int) -> Int = { Int.random(in: 0..<$0) }
    ) -> String {
        let options = lines(for: kind, pet: pet)
        guard !options.isEmpty else { return "" }
        let index = min(max(0, pick(options.count)), options.count - 1)
        return options[index]
    }

    static func lines(for kind: SpeechKind, pet: Pet) -> [String] {
        let sound = pet.species.sound.capitalized
        switch kind {
        case .hello:
            switch pet.personality {
            case .gentle: return ["Hello. I'm \(pet.name). I'll keep you company.", "\(sound). This looks like a nice desk."]
            case .playful: return ["Hi hi hi! I'm \(pet.name)! Is this my desk now?", "\(sound)! New home! I love it already."]
            case .sleepy: return ["Oh, hello. I'm \(pet.name). Wake me if anything happens.", "\(sound)... nice desk. Good for naps."]
            case .sassy: return ["I'm \(pet.name). I suppose this desk will do.", "\(sound). I live here now. You're welcome."]
            }
        case .welcomeBack(let minutes):
            let long = minutes >= 60
            switch pet.personality {
            case .gentle: return [long ? "You're back. I missed you." : "Welcome back.", "There you are. I kept your seat warm."]
            case .playful: return ["You're back! You're back!", long ? "That was SO long. Tell me everything." : "\(sound)! Missed you!"]
            case .sleepy: return ["Mm? Oh, you're back. I napped for both of us.", "Welcome back. I only slept a little."]
            case .sassy: return [long ? "Oh, you remembered I exist." : "Back already?", "I wasn't waiting. I was just sitting here."]
            }
        case .petted:
            switch pet.personality {
            case .gentle: return ["That's lovely. Thank you.", "\(sound)...", "More, please."]
            case .playful: return ["Hehe! Again!", "\(sound)! \(sound)!", "Yes! That spot!"]
            case .sleepy: return ["Mmm. Don't stop.", "\(sound)... so cosy.", "I could fall asleep like this."]
            case .sassy: return ["Fine. You may continue.", "I didn't ask for this. Keep going.", "\(sound). Acceptable."]
            }
        case .chatter(let hour):
            var lines: [String]
            switch hour {
            case 5..<11: lines = ["Good morning. Have you had water yet?", "Morning light is the best light."]
            case 11..<14: lines = ["Is it lunch time? It feels like lunch time.", "Don't skip lunch for a screen."]
            case 14..<18: lines = ["A little stretch would feel nice about now.", "You've been at this a while. Proud of you."]
            case 18..<22: lines = ["The day's nearly done. You did enough.", "Evening already. Time flies on this desk."]
            default: lines = ["It's getting late. Bed soon?", "The screen will still be here tomorrow."]
            }
            switch pet.personality {
            case .gentle: lines += ["I like sitting here with you."]
            case .playful: lines += ["I'm bored. Want to pet me?", "\(sound)! Just saying hi."]
            case .sleepy: lines += ["I might nap. Don't mind me.", "Yawn."]
            case .sassy: lines += ["That's a lot of tabs. No judgement. Some judgement."]
            }
            return lines
        case .companion(let other):
            return ["\(other) keeps looking at me.", "\(other) and I are friends now.", "Shh. \(other) is plotting something."]
        case .reminder(let title):
            switch pet.personality {
            case .gentle: return ["A small reminder: \(title)."]
            case .playful: return ["Hey hey! It's time: \(title)!"]
            case .sleepy: return ["Mm, before I forget: \(title)."]
            case .sassy: return ["You asked me to say it: \(title)."]
            }
        case .reminderDone:
            return ["Nicely done.", "Good. I'm proud of you.", "\(sound)! All sorted."]
        case .wokenUp:
            return ["Mm? I'm up, I'm up.", "\(sound)... was I asleep?"]
        case .trick(let trick):
            switch trick {
            case .running: return ["Zoomies!", "Catch me!", "Wheee!"]
            case .playing: return ["Ball! Ball! BALL!", "Mine. My ball.", "Throw it again!"]
            case .rolling: return ["Belly rub, please?", "Tummy time."]
            case .spinning: return ["Who keeps following me?", "Almost got it!"]
            case .fetching: return ["Wait here! I'll get you something!", "I know just the thing!"]
            case .presenting: return ["I brought you this!", "For you! It's my best one.", "Look what I found!"]
            case .bowing: return ["Play with me!", "\(sound)! \(sound)! Let's play!"]
            default: return ["\(sound)!"]
            }
        }
    }
}
