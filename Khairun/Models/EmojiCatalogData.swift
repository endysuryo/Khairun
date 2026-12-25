import Foundation

/// Official Unicode CLDR emojis arranged in native macOS Character Viewer (⌃⌘Space) category and visual order.
enum EmojiCatalogData {
    struct RawCategory {
        let id: String
        let title: String
        let tabIcon: String
        let tsvRows: String
    }

    static let categories: [RawCategory] = [
        RawCategory(
            id: "smileys",
            title: "Smileys & People",
            tabIcon: "😀",
            tsvRows: #"""
😀	Grinning face
😃	Grinning face with big eyes
😄	Grinning face with smiling eyes
😁	Beaming face with smiling eyes
😆	Grinning squinting face
😅	Grinning face with sweat
🤣	Rolling on the floor laughing
😂	Face with tears of joy
🙂	Slightly smiling face
🙃	Upside-down face
🫠	Melting face
😉	Winking face
😊	Smiling face with smiling eyes
😇	Smiling face with halo
🥰	Smiling face with hearts
😍	Smiling face with heart-eyes
🤩	Star-struck
😘	Face blowing a kiss
😗	Kissing face
☺️	Smiling face
😚	Kissing face with closed eyes
😙	Kissing face with smiling eyes
🥲	Smiling face with tear
😋	Face savoring food
😛	Face with tongue
😜	Winking face with tongue
🤪	Zany face
😝	Squinting face with tongue
🤑	Money-mouth face
🤗	Smiling face with open hands
🤭	Face with hand over mouth
🫢	Face with open eyes and hand over mouth
🫣	Face with peeking eye
🤫	Shushing face
🤔	Thinking face
🫡	Saluting face
🤐	Zipper-mouth face
🤨	Face with raised eyebrow
😐	Neutral face
😑	Expressionless face
😶	Face without mouth
🫥	Dotted line face
😶‍🌫️	Face in clouds
😏	Smirking face
😒	Unamused face
🙄	Face with rolling eyes
😬	Grimacing face
😮‍💨	Face exhaling
🤥	Lying face
🫨	Shaking face
🙂‍↔️	Head shaking horizontally
🙂‍↕️	Head shaking vertically
😌	Relieved face
😔	Pensive face
😪	Sleepy face
🤤	Drooling face
😴	Sleeping face
😷	Face with medical mask
🤒	Face with thermometer
🤕	Face with head-bandage
🤢	Nauseated face
🤮	Face vomiting
🤧	Sneezing face
🥵	Hot face
🥶	Cold face
🥴	Woozy face
😵	Face with crossed-out eyes
😵‍💫	Face with spiral eyes
🤯	Exploding head
🤠	Cowboy hat face
🥳	Partying face
🥸	Disguised face
😎	Smiling face with sunglasses
🤓	Nerd face
🧐	Face with monocle
😕	Confused face
🫤	Face with diagonal mouth
😟	Worried face
🙁	Slightly frowning face
☹️	Frowning face
😮	Face with open mouth
😯	Hushed face
😲	Astonished face
😳	Flushed face
🥺	Pleading face
🥹	Face holding back tears
😦	Frowning face with open mouth
😧	Anguished face
😨	Fearful face
😰	Anxious face with sweat
😥	Sad but relieved face
😢	Crying face
😭	Loudly crying face
😱	Face screaming in fear
😖	Confounded face
😣	Persevering face
😞	Disappointed face
😓	Downcast face with sweat
😩	Weary face
😫	Tired face
🥱	Yawning face
😤	Face with steam from nose
😡	Enraged face
😠	Angry face
🤬	Face with symbols on mouth
😈	Smiling face with horns
👿	Angry face with horns
💀	Skull
☠️	Skull and crossbones
💩	Pile of poo
🤡	Clown face
👹	Ogre
👺	Goblin
👻	Ghost
👽	Alien
👾	Alien monster
🤖	Robot
😺	Grinning cat
😸	Grinning cat with smiling eyes
😹	Cat with tears of joy
😻	Smiling cat with heart-eyes
😼	Cat with wry smile
😽	Kissing cat
🙀	Weary cat
😿	Crying cat
😾	Pouting cat
🙈	See-no-evil monkey
🙉	Hear-no-evil monkey
🙊	Speak-no-evil monkey
💋	Kiss mark
💯	Hundred points
💢	Anger symbol
💥	Collision
💫	Dizzy
💦	Sweat droplets
💨	Dashing away
🕳️	Hole
💬	Speech balloon
👁️‍🗨️	Eye in speech bubble
🗨️	Left speech bubble
🗯️	Right anger bubble
💭	Thought balloon
💤	ZZZ
👋	Waving hand
🤚	Raised back of hand
🖐️	Hand with fingers splayed
✋	Raised hand
🖖	Vulcan salute
🫱	Rightwards hand
🫲	Leftwards hand
🫳	Palm down hand
🫴	Palm up hand
🫷	Leftwards pushing hand
🫸	Rightwards pushing hand
👌	OK hand
🤌	Pinched fingers
🤏	Pinching hand
✌️	Victory hand
🤞	Crossed fingers
🫰	Hand with index finger and thumb crossed
🤟	Love-you gesture
🤘	Sign of the horns
🤙	Call me hand
👈	Backhand index pointing left
👉	Backhand index pointing right
👆	Backhand index pointing up
🖕	Middle finger
👇	Backhand index pointing down
☝️	Index pointing up
🫵	Index pointing at the viewer
👍	Thumbs up
👎	Thumbs down
✊	Raised fist
👊	Oncoming fist
🤛	Left-facing fist
🤜	Right-facing fist
👏	Clapping hands
🙌	Raising hands
🫶	Heart hands
👐	Open hands
🤲	Palms up together
🤝	Handshake
🙏	Folded hands
✍️	Writing hand
💅	Nail polish
🤳	Selfie
💪	Flexed biceps
🦾	Mechanical arm
🦿	Mechanical leg
🦵	Leg
🦶	Foot
👂	Ear
🦻	Ear with hearing aid
👃	Nose
🧠	Brain
🫀	Anatomical heart
🫁	Lungs
🦷	Tooth
🦴	Bone
👀	Eyes
👁️	Eye
👅	Tongue
👄	Mouth
🫦	Biting lip
🫩	Face with bags under eyes
👶	Baby
🧒	Child
👦	Boy
👧	Girl
🧑	Person
👱	Person: blond hair
👨	Man
🧔	Person: beard
🧔‍♂️	Man: beard
👨‍🦰	Man: red hair
👨‍🦱	Man: curly hair
👨‍🦳	Man: white hair
👨‍🦲	Man: bald
👩	Woman
👩‍🦰	Woman: red hair
🧑‍🦰	Person: red hair
👩‍🦱	Woman: curly hair
🧑‍🦱	Person: curly hair
👩‍🦳	Woman: white hair
🧑‍🦳	Person: white hair
👩‍🦲	Woman: bald
🧑‍🦲	Person: bald
👱‍♀️	Woman: blond hair
👱‍♂️	Man: blond hair
🧓	Older person
👴	Old man
👵	Old woman
🙍	Person frowning
🙍‍♂️	Man frowning
🙍‍♀️	Woman frowning
🙎	Person pouting
🙎‍♂️	Man pouting
🙎‍♀️	Woman pouting
🙅	Person gesturing NO
🙅‍♂️	Man gesturing NO
🙅‍♀️	Woman gesturing NO
🙆	Person gesturing OK
🙆‍♂️	Man gesturing OK
🙆‍♀️	Woman gesturing OK
💁	Person tipping hand
💁‍♂️	Man tipping hand
💁‍♀️	Woman tipping hand
🙋	Person raising hand
🙋‍♂️	Man raising hand
🙋‍♀️	Woman raising hand
🧏	Deaf person
🧏‍♂️	Deaf man
🧏‍♀️	Deaf woman
🙇	Person bowing
🙇‍♂️	Man bowing
🙇‍♀️	Woman bowing
🤦	Person facepalming
🤦‍♂️	Man facepalming
🤦‍♀️	Woman facepalming
🤷	Person shrugging
🤷‍♂️	Man shrugging
🤷‍♀️	Woman shrugging
🧑‍⚕️	Health worker
👨‍⚕️	Man health worker
👩‍⚕️	Woman health worker
🧑‍🎓	Student
👨‍🎓	Man student
👩‍🎓	Woman student
🧑‍🏫	Teacher
👨‍🏫	Man teacher
👩‍🏫	Woman teacher
🧑‍⚖️	Judge
👨‍⚖️	Man judge
👩‍⚖️	Woman judge
🧑‍🌾	Farmer
👨‍🌾	Man farmer
👩‍🌾	Woman farmer
🧑‍🍳	Cook
👨‍🍳	Man cook
👩‍🍳	Woman cook
🧑‍🔧	Mechanic
👨‍🔧	Man mechanic
👩‍🔧	Woman mechanic
🧑‍🏭	Factory worker
👨‍🏭	Man factory worker
👩‍🏭	Woman factory worker
🧑‍💼	Office worker
👨‍💼	Man office worker
👩‍💼	Woman office worker
🧑‍🔬	Scientist
👨‍🔬	Man scientist
👩‍🔬	Woman scientist
🧑‍💻	Technologist
👨‍💻	Man technologist
👩‍💻	Woman technologist
🧑‍🎤	Singer
👨‍🎤	Man singer
👩‍🎤	Woman singer
🧑‍🎨	Artist
👨‍🎨	Man artist
👩‍🎨	Woman artist
🧑‍✈️	Pilot
👨‍✈️	Man pilot
👩‍✈️	Woman pilot
🧑‍🚀	Astronaut
👨‍🚀	Man astronaut
👩‍🚀	Woman astronaut
🧑‍🚒	Firefighter
👨‍🚒	Man firefighter
👩‍🚒	Woman firefighter
👮	Police officer
👮‍♂️	Man police officer
👮‍♀️	Woman police officer
🕵️	Detective
🕵️‍♂️	Man detective
🕵️‍♀️	Woman detective
💂	Guard
💂‍♂️	Man guard
💂‍♀️	Woman guard
🥷	Ninja
👷	Construction worker
👷‍♂️	Man construction worker
👷‍♀️	Woman construction worker
🫅	Person with crown
🤴	Prince
👸	Princess
👳	Person wearing turban
👳‍♂️	Man wearing turban
👳‍♀️	Woman wearing turban
👲	Person with skullcap
🧕	Woman with headscarf
🤵	Person in tuxedo
🤵‍♂️	Man in tuxedo
👰	Person with veil
👰‍♀️	Woman with veil
🤰	Pregnant woman
🤱	Breast-feeding
👩‍🍼	Woman feeding baby
👨‍🍼	Man feeding baby
🧑‍🍼	Person feeding baby
👼	Baby angel
🎅	Santa Claus
🤶	Mrs. Claus
🦸	Superhero
🦸‍♂️	Man superhero
🦸‍♀️	Woman superhero
🦹	Supervillain
🦹‍♂️	Man supervillain
🦹‍♀️	Woman supervillain
🧙	Mage
🧙‍♂️	Man mage
🧙‍♀️	Woman mage
🧚	Fairy
🧚‍♂️	Man fairy
🧚‍♀️	Woman fairy
🧛	Vampire
🧛‍♂️	Man vampire
🧛‍♀️	Woman vampire
🧜	Merperson
🧜‍♂️	Merman
🧜‍♀️	Mermaid
🧝	Elf
🧝‍♂️	Man elf
🧝‍♀️	Woman elf
🧞	Genie
🧞‍♂️	Man genie
🧞‍♀️	Woman genie
🧟	Zombie
🧟‍♂️	Man zombie
🧟‍♀️	Woman zombie
🧌	Troll
💆	Person getting massage
💆‍♂️	Man getting massage
💆‍♀️	Woman getting massage
💇	Person getting haircut
💇‍♂️	Man getting haircut
💇‍♀️	Woman getting haircut
🚶	Person walking
🚶‍♂️	Man walking
🚶‍♀️	Woman walking
🚶‍➡️	Person walking facing right
🚶‍♀️‍➡️	Woman walking facing right
🚶‍♂️‍➡️	Man walking facing right
🧍	Person standing
🧍‍♂️	Man standing
🧍‍♀️	Woman standing
🧎	Person kneeling
🧎‍♂️	Man kneeling
🧎‍♀️	Woman kneeling
🧎‍➡️	Person kneeling facing right
🧎‍♀️‍➡️	Woman kneeling facing right
🧎‍♂️‍➡️	Man kneeling facing right
🧑‍🦯	Person with white cane
🧑‍🦯‍➡️	Person with white cane facing right
👨‍🦯	Man with white cane
👨‍🦯‍➡️	Man with white cane facing right
👩‍🦯	Woman with white cane
👩‍🦯‍➡️	Woman with white cane facing right
🧑‍🦼	Person in motorized wheelchair
🧑‍🦼‍➡️	Person in motorized wheelchair facing right
👨‍🦼	Man in motorized wheelchair
👨‍🦼‍➡️	Man in motorized wheelchair facing right
👩‍🦼	Woman in motorized wheelchair
👩‍🦼‍➡️	Woman in motorized wheelchair facing right
🧑‍🦽	Person in manual wheelchair
🧑‍🦽‍➡️	Person in manual wheelchair facing right
👨‍🦽	Man in manual wheelchair
👨‍🦽‍➡️	Man in manual wheelchair facing right
👩‍🦽	Woman in manual wheelchair
👩‍🦽‍➡️	Woman in manual wheelchair facing right
🏃	Person running
🏃‍♂️	Man running
🏃‍♀️	Woman running
🏃‍➡️	Person running facing right
🏃‍♀️‍➡️	Woman running facing right
🏃‍♂️‍➡️	Man running facing right
💃	Woman dancing
🕺	Man dancing
🕴️	Person in suit levitating
👯	People with bunny ears
👯‍♂️	Men with bunny ears
👯‍♀️	Women with bunny ears
🧖	Person in steamy room
🧖‍♂️	Man in steamy room
🧖‍♀️	Woman in steamy room
🧗	Person climbing
🧗‍♂️	Man climbing
🧗‍♀️	Woman climbing
🤺	Person fencing
🏇	Horse racing
🏌️	Person golfing
🏌️‍♂️	Man golfing
🏌️‍♀️	Woman golfing
🏄	Person surfing
🏄‍♂️	Man surfing
🏄‍♀️	Woman surfing
🚣	Person rowing boat
🚣‍♂️	Man rowing boat
🚣‍♀️	Woman rowing boat
🏊	Person swimming
🏊‍♂️	Man swimming
🏊‍♀️	Woman swimming
⛹️	Person bouncing ball
⛹️‍♂️	Man bouncing ball
⛹️‍♀️	Woman bouncing ball
🏋️	Person lifting weights
🏋️‍♂️	Man lifting weights
🏋️‍♀️	Woman lifting weights
🚴	Person biking
🚴‍♂️	Man biking
🚴‍♀️	Woman biking
🚵	Person mountain biking
🚵‍♂️	Man mountain biking
🚵‍♀️	Woman mountain biking
🤸	Person cartwheeling
🤸‍♂️	Man cartwheeling
🤸‍♀️	Woman cartwheeling
🤼	People wrestling
🤼‍♂️	Men wrestling
🤼‍♀️	Women wrestling
🤽	Person playing water polo
🤽‍♂️	Man playing water polo
🤽‍♀️	Woman playing water polo
🤾	Person playing handball
🤾‍♂️	Man playing handball
🤾‍♀️	Woman playing handball
🤹	Person juggling
🤹‍♂️	Man juggling
🤹‍♀️	Woman juggling
🧘	Person in lotus position
🧘‍♂️	Man in lotus position
🧘‍♀️	Woman in lotus position
🧑‍🤝‍🧑	People holding hands
👫	Woman and man holding hands
💏	Kiss
👩‍❤️‍💋‍👨	Kiss: woman, man
💑	Couple with heart
👩‍❤️‍👨	Couple with heart: woman, man
👨‍👩‍👦	Family: man, woman, boy
👨‍👩‍👧	Family: man, woman, girl
👨‍👩‍👧‍👦	Family: man, woman, girl, boy
👨‍👩‍👦‍👦	Family: man, woman, boy, boy
👨‍👩‍👧‍👧	Family: man, woman, girl, girl
👨‍👦	Family: man, boy
👨‍👦‍👦	Family: man, boy, boy
👨‍👧	Family: man, girl
👨‍👧‍👦	Family: man, girl, boy
👨‍👧‍👧	Family: man, girl, girl
👩‍👦	Family: woman, boy
👩‍👦‍👦	Family: woman, boy, boy
👩‍👧	Family: woman, girl
👩‍👧‍👦	Family: woman, girl, boy
👩‍👧‍👧	Family: woman, girl, girl
🗣️	Speaking head
👤	Bust in silhouette
👥	Busts in silhouette
🫂	People hugging
👪	Family
🧑‍🧑‍🧒	Family: adult, adult, child
🧑‍🧑‍🧒‍🧒	Family: adult, adult, child, child
🧑‍🧒	Family: adult, child
🧑‍🧒‍🧒	Family: adult, child, child
👣	Footprints
🫆	Fingerprint
👓	Glasses
🕶️	Sunglasses
🥽	Goggles
🥼	Lab coat
🦺	Safety vest
👔	Necktie
👕	T-shirt
👖	Jeans
🧣	Scarf
🧤	Gloves
🧥	Coat
🧦	Socks
👗	Dress
👘	Kimono
🥻	Sari
🩱	One-piece swimsuit
🩲	Briefs
🩳	Shorts
👙	Bikini
👚	Woman’s clothes
🪭	Folding hand fan
👛	Purse
👜	Handbag
👝	Clutch bag
🎒	Backpack
🩴	Thong sandal
👞	Man’s shoe
👟	Running shoe
🥾	Hiking boot
🥿	Flat shoe
👠	High-heeled shoe
👡	Woman’s sandal
👢	Woman’s boot
🪮	Hair pick
👑	Crown
👒	Woman’s hat
🎩	Top hat
🎓	Graduation cap
🧢	Billed cap
🪖	Military helmet
⛑️	Rescue worker’s helmet
💄	Lipstick
💍	Ring
"""#
        ),
        RawCategory(
            id: "animals",
            title: "Animals & Nature",
            tabIcon: "🐻",
            tsvRows: #"""
🐶	Dog face
🐱	Cat face
🐭	Mouse face
🐹	Hamster
🐰	Rabbit face
🦊	Fox
🐻	Bear
🐼	Panda
🐻‍❄️	Polar bear
🐨	Koala
🐯	Tiger face
🦁	Lion
🐮	Cow face
🐷	Pig face
🐽	Pig nose
🐸	Frog
🐵	Monkey face
🐒	Monkey
🐔	Chicken
🐧	Penguin
🐦	Bird
🐦‍⬛	Black bird
🐤	Baby chick
🐣	Hatching chick
🐥	Front-facing baby chick
🦆	Duck
🦅	Eagle
🦉	Owl
🦇	Bat
🐺	Wolf
🐗	Boar
🐴	Horse face
🦄	Unicorn
🐝	Honeybee
🪱	Worm
🐛	Bug
🦋	Butterfly
🐌	Snail
🐞	Lady beetle
🐜	Ant
🪰	Fly
🪲	Beetle
🪳	Cockroach
🦟	Mosquito
🦗	Cricket
🕷️	Spider
🕸️	Spider web
🦂	Scorpion
🐢	Turtle
🐍	Snake
🦎	Lizard
🦖	T-Rex
🦕	Sauropod
🐙	Octopus
🦑	Squid
🦐	Shrimp
🦞	Lobster
🦀	Crab
🐡	Blowfish
🐠	Tropical fish
🐟	Fish
🐬	Dolphin
🐳	Spouting whale
🐋	Whale
🦈	Shark
🦭	Seal
🐊	Crocodile
🐅	Tiger
🐆	Leopard
🦓	Zebra
🦍	Gorilla
🦧	Orangutan
🦣	Mammoth
🐘	Elephant
🦛	Hippopotamus
🦏	Rhinoceros
🐪	Camel
🐫	Two-hump camel
🦒	Giraffe
🦘	Kangaroo
🦬	Bison
🐃	Water buffalo
🐂	Ox
🐄	Cow
🐎	Horse
🐖	Pig
🐏	Ram
🐑	Ewe
🦙	Llama
🐐	Goat
🦌	Deer
🐕	Dog
🐩	Poodle
🦮	Guide dog
🐕‍🦺	Service dog
🐈	Cat
🐈‍⬛	Black cat
🪶	Feather
🐓	Rooster
🦃	Turkey
🦤	Dodo
🦚	Peacock
🦜	Parrot
🦢	Swan
🦩	Flamingo
🕊️	Dove
🐇	Rabbit
🦝	Raccoon
🦨	Skunk
🦡	Badger
🦫	Beaver
🦦	Otter
🦥	Sloth
🐁	Mouse
🐀	Rat
🐿️	Chipmunk
🦔	Hedgehog
🐾	Paw prints
🐉	Dragon
🐲	Dragon face
🐦‍🔥	Phoenix
🌵	Cactus
🎄	Christmas tree
🌲	Evergreen tree
🌳	Deciduous tree
🌴	Palm tree
🪵	Wood
🌱	Seedling
🌿	Herb
☘️	Shamrock
🍀	Four leaf clover
🎍	Pine decoration
🪴	Potted plant
🎋	Tanabata tree
🍃	Leaf fluttering in wind
🍂	Fallen leaf
🍁	Maple leaf
🪺	Nest with eggs
🪹	Empty nest
🍄	Mushroom
🍄‍🟫	Brown mushroom
🐚	Spiral shell
🪸	Coral
🌾	Sheaf of rice
💐	Bouquet
🌷	Tulip
🌹	Rose
🥀	Wilted flower
🪷	Lotus
🌺	Hibiscus
🌸	Cherry blossom
🌼	Blossom
🌻	Sunflower
🪻	Hyacinth
🌞	Sun with face
🌝	Full moon face
🌛	First quarter moon face
🌜	Last quarter moon face
🌚	New moon face
🌕	Full moon
🌖	Waning gibbous moon
🌗	Last quarter moon
🌘	Waning crescent moon
🌑	New moon
🌒	Waxing crescent moon
🌓	First quarter moon
🌔	Waxing gibbous moon
🌙	Crescent moon
🌎	Globe showing Americas
🌍	Globe showing Europe-Africa
🌏	Globe showing Asia-Australia
🪐	Ringed planet
⭐	Star
🌟	Glowing star
✨	Sparkles
⚡	High voltage
☄️	Comet
🔥	Fire
🌪️	Tornado
🌈	Rainbow
☀️	Sun
🌤️	Sun behind small cloud
⛅	Sun behind cloud
🌥️	Sun behind large cloud
☁️	Cloud
🌦️	Sun behind rain cloud
🌧️	Cloud with rain
⛈️	Cloud with lightning and rain
🌩️	Cloud with lightning
🌨️	Cloud with snow
❄️	Snowflake
☃️	Snowman
⛄	Snowman without snow
🌬️	Wind face
💧	Droplet
🫧	Bubbles
☔	Umbrella with rain drops
☂️	Umbrella
🌊	Water wave
🌫️	Fog
🫎	Moose
🫏	Donkey
🪽	Wing
🪿	Goose
🪼	Jellyfish
🪾	Leafless tree
🌂	Closed umbrella
"""#
        ),
        RawCategory(
            id: "food",
            title: "Food & Drink",
            tabIcon: "🍔",
            tsvRows: #"""
🍏	Green apple
🍎	Red apple
🍐	Pear
🍊	Tangerine
🍋	Lemon
🍋‍🟩	Lime
🍌	Banana
🍉	Watermelon
🍇	Grapes
🍓	Strawberry
🫐	Blueberries
🍈	Melon
🍒	Cherries
🍑	Peach
🥭	Mango
🍍	Pineapple
🥥	Coconut
🥝	Kiwi fruit
🍅	Tomato
🍆	Eggplant
🥑	Avocado
🥦	Broccoli
🥬	Leafy green
🥒	Cucumber
🌶️	Hot pepper
🫑	Bell pepper
🌽	Ear of corn
🥕	Carrot
🫒	Olive
🧄	Garlic
🧅	Onion
🥔	Potato
🍠	Roasted sweet potato
🫚	Ginger root
🥐	Croissant
🥯	Bagel
🍞	Bread
🥖	Baguette bread
🥨	Pretzel
🧀	Cheese wedge
🥚	Egg
🍳	Cooking
🧈	Butter
🥞	Pancakes
🧇	Waffle
🥓	Bacon
🥩	Cut of meat
🍗	Poultry leg
🍖	Meat on bone
🌭	Hot dog
🍔	Hamburger
🍟	French fries
🍕	Pizza
🫓	Flatbread
🥪	Sandwich
🥙	Stuffed flatbread
🧆	Falafel
🌮	Taco
🌯	Burrito
🫔	Tamale
🥗	Green salad
🥘	Shallow pan of food
🫕	Fondue
🥫	Canned food
🍝	Spaghetti
🍜	Steaming bowl
🍲	Pot of food
🍛	Curry rice
🍣	Sushi
🍱	Bento box
🥟	Dumpling
🦪	Oyster
🍤	Fried shrimp
🍙	Rice ball
🍚	Cooked rice
🍘	Rice cracker
🍥	Fish cake with swirl
🥠	Fortune cookie
🥮	Moon cake
🍢	Oden
🍡	Dango
🍧	Shaved ice
🍨	Ice cream
🍦	Soft ice cream
🥧	Pie
🧁	Cupcake
🍰	Shortcake
🎂	Birthday cake
🍮	Custard
🍭	Lollipop
🍬	Candy
🍫	Chocolate bar
🍿	Popcorn
🍩	Doughnut
🍪	Cookie
🌰	Chestnut
🥜	Peanuts
🫘	Beans
🍯	Honey pot
🥛	Glass of milk
🍼	Baby bottle
🫖	Teapot
☕	Hot beverage
🍵	Teacup without handle
🧃	Beverage box
🥤	Cup with straw
🧋	Bubble tea
🫙	Jar
🍶	Sake
🍺	Beer mug
🍻	Clinking beer mugs
🥂	Clinking glasses
🍷	Wine glass
🫗	Pouring liquid
🥃	Tumbler glass
🍸	Cocktail glass
🍹	Tropical drink
🧉	Mate
🍾	Bottle with popping cork
🧊	Ice
🥄	Spoon
🍴	Fork and knife
🍽️	Fork and knife with plate
🥣	Bowl with spoon
🥡	Takeout box
🥢	Chopsticks
🧂	Salt
🫛	Pea pod
🫜	Root vegetable
"""#
        ),
        RawCategory(
            id: "activities",
            title: "Activity",
            tabIcon: "⚽️",
            tsvRows: #"""
⚽	Soccer ball
🏀	Basketball
🏈	American football
⚾	Baseball
🥎	Softball
🎾	Tennis
🏐	Volleyball
🏉	Rugby football
🥏	Flying disc
🎱	Pool 8 ball
🪀	Yo-yo
🏓	Ping pong
🏸	Badminton
🏒	Ice hockey
🏑	Field hockey
🥍	Lacrosse
🏏	Cricket game
🪃	Boomerang
🥅	Goal net
⛳	Flag in hole
🪁	Kite
🏹	Bow and arrow
🎣	Fishing pole
🤿	Diving mask
🥊	Boxing glove
🥋	Martial arts uniform
🎽	Running shirt
🛹	Skateboard
🛼	Roller skate
🛷	Sled
⛸️	Ice skate
🥌	Curling stone
🎿	Skis
⛷️	Skier
🏂	Snowboarder
🪂	Parachute
🏆	Trophy
🥇	1st place medal
🥈	2nd place medal
🥉	3rd place medal
🏅	Sports medal
🎖️	Military medal
🏵️	Rosette
🎗️	Reminder ribbon
🎫	Ticket
🎟️	Admission tickets
🎪	Circus tent
🎭	Performing arts
🩰	Ballet shoes
🎨	Artist palette
🎬	Clapper board
🎤	Microphone
🎧	Headphone
🎼	Musical score
🎹	Musical keyboard
🥁	Drum
🪘	Long drum
🎷	Saxophone
🎺	Trumpet
🪗	Accordion
🎸	Guitar
🪕	Banjo
🎻	Violin
🪈	Flute
🎲	Game die
♟️	Chess pawn
🎯	Bullseye
🎳	Bowling
🎮	Video game
🎰	Slot machine
🧩	Puzzle piece
🎃	Jack-o-lantern
🎆	Fireworks
🎇	Sparkler
🧨	Firecracker
🎈	Balloon
🎉	Party popper
🎊	Confetti ball
🎎	Japanese dolls
🎏	Carp streamer
🎐	Wind chime
🎑	Moon viewing ceremony
🧧	Red envelope
🎀	Ribbon
🎁	Wrapped gift
♠️	Spade suit
♥️	Heart suit
♦️	Diamond suit
♣️	Club suit
🃏	Joker
🀄	Mahjong red dragon
🎴	Flower playing cards
🧵	Thread
🪡	Sewing needle
🧶	Yarn
🪢	Knot
🪇	Maracas
🪉	Harp
"""#
        ),
        RawCategory(
            id: "travel",
            title: "Travel & Places",
            tabIcon: "🚗",
            tsvRows: #"""
🚗	Automobile
🚕	Taxi
🚙	Sport utility vehicle
🚌	Bus
🚎	Trolleybus
🏎️	Racing car
🚓	Police car
🚑	Ambulance
🚒	Fire engine
🚐	Minibus
🛻	Pickup truck
🚚	Delivery truck
🚛	Articulated lorry
🚜	Tractor
🦯	White cane
🦽	Manual wheelchair
🦼	Motorized wheelchair
🛴	Kick scooter
🚲	Bicycle
🛵	Motor scooter
🏍️	Motorcycle
🛺	Auto rickshaw
🚨	Police car light
🚔	Oncoming police car
🚍	Oncoming bus
🚘	Oncoming automobile
🚖	Oncoming taxi
🛞	Wheel
🚡	Aerial tramway
🚠	Mountain cableway
🚟	Suspension railway
🚃	Railway car
🚋	Tram car
🚞	Mountain railway
🚝	Monorail
🚄	High-speed train
🚅	Bullet train
🚈	Light rail
🚂	Locomotive
🚆	Train
🚇	Metro
🚊	Tram
🚉	Station
✈️	Airplane
🛫	Airplane departure
🛬	Airplane arrival
🛩️	Small airplane
💺	Seat
🛰️	Satellite
🚀	Rocket
🛸	Flying saucer
🚁	Helicopter
🛶	Canoe
⛵	Sailboat
🚤	Speedboat
🛥️	Motor boat
🛳️	Passenger ship
⛴️	Ferry
🚢	Ship
⚓	Anchor
🛟	Ring buoy
⛽	Fuel pump
🚧	Construction
🚦	Vertical traffic light
🚥	Horizontal traffic light
🚏	Bus stop
🗺️	World map
🗿	Moai
🗽	Statue of Liberty
🗼	Tokyo tower
🏰	Castle
🏯	Japanese castle
🏟️	Stadium
🎡	Ferris wheel
🎢	Roller coaster
🎠	Carousel horse
⛲	Fountain
⛱️	Umbrella on ground
🏖️	Beach with umbrella
🏝️	Desert island
🏜️	Desert
🌋	Volcano
⛰️	Mountain
🏔️	Snow-capped mountain
🗻	Mount fuji
🏕️	Camping
⛺	Tent
🛖	Hut
🏠	House
🏡	House with garden
🏘️	Houses
🏚️	Derelict house
🏗️	Building construction
🏭	Factory
🏢	Office building
🏬	Department store
🏣	Japanese post office
🏤	Post office
🏥	Hospital
🏦	Bank
🏨	Hotel
🏪	Convenience store
🏫	School
🏩	Love hotel
💒	Wedding
🏛️	Classical building
⛪	Church
🕌	Mosque
🕍	Synagogue
🛕	Hindu temple
🕋	Kaaba
⛩️	Shinto shrine
🛤️	Railway track
🛣️	Motorway
🗾	Map of Japan
🏞️	National park
🌅	Sunrise
🌄	Sunrise over mountains
🌠	Shooting star
🌇	Sunset
🌆	Cityscape at dusk
🏙️	Cityscape
🌃	Night with stars
🌌	Milky way
🌉	Bridge at night
🌁	Foggy
🪨	Rock
🛝	Playground slide
🧳	Luggage
"""#
        ),
        RawCategory(
            id: "objects",
            title: "Objects",
            tabIcon: "💡",
            tsvRows: #"""
⌚	Watch
📱	Mobile phone
📲	Mobile phone with arrow
💻	Laptop
⌨️	Keyboard
🖥️	Desktop computer
🖨️	Printer
🖱️	Computer mouse
🖲️	Trackball
🕹️	Joystick
🗜️	Clamp
💽	Computer disk
💾	Floppy disk
💿	Optical disk
📀	Dvd
📼	Videocassette
📷	Camera
📸	Camera with flash
📹	Video camera
🎥	Movie camera
📽️	Film projector
🎞️	Film frames
📞	Telephone receiver
☎️	Telephone
📟	Pager
📠	Fax machine
📺	Television
📻	Radio
🎙️	Studio microphone
🎚️	Level slider
🎛️	Control knobs
🧭	Compass
⏱️	Stopwatch
⏲️	Timer clock
⏰	Alarm clock
🕰️	Mantelpiece clock
⌛	Hourglass done
⏳	Hourglass not done
📡	Satellite antenna
🔋	Battery
🪫	Low battery
🔌	Electric plug
💡	Light bulb
🔦	Flashlight
🕯️	Candle
🪔	Diya lamp
🧯	Fire extinguisher
🛢️	Oil drum
💸	Money with wings
💵	Dollar banknote
💴	Yen banknote
💶	Euro banknote
💷	Pound banknote
🪙	Coin
💰	Money bag
💳	Credit card
💎	Gem stone
⚖️	Balance scale
🪜	Ladder
🧰	Toolbox
🪛	Screwdriver
🔧	Wrench
🔨	Hammer
⚒️	Hammer and pick
🛠️	Hammer and wrench
⛏️	Pick
🪚	Carpentry saw
🔩	Nut and bolt
⚙️	Gear
🪤	Mouse trap
🧱	Brick
⛓️	Chains
⛓️‍💥	Broken chain
🧲	Magnet
🔫	Water pistol
💣	Bomb
🪓	Axe
🔪	Kitchen knife
🗡️	Dagger
⚔️	Crossed swords
🛡️	Shield
🚬	Cigarette
⚰️	Coffin
🪦	Headstone
⚱️	Funeral urn
🏺	Amphora
🔮	Crystal ball
📿	Prayer beads
🧿	Nazar amulet
🪬	Hamsa
💈	Barber pole
⚗️	Alembic
🔭	Telescope
🔬	Microscope
🩹	Adhesive bandage
🩺	Stethoscope
💊	Pill
💉	Syringe
🩸	Drop of blood
🧬	Dna
🦠	Microbe
🧫	Petri dish
🧪	Test tube
🌡️	Thermometer
🧹	Broom
🪠	Plunger
🧺	Basket
🧻	Roll of paper
🚽	Toilet
🚰	Potable water
🚿	Shower
🛁	Bathtub
🛀	Person taking bath
🧼	Soap
🪥	Toothbrush
🪒	Razor
🧽	Sponge
🪣	Bucket
🧴	Lotion bottle
🛎️	Bellhop bell
🔑	Key
🗝️	Old key
🚪	Door
🪑	Chair
🛋️	Couch and lamp
🛏️	Bed
🛌	Person in bed
🧸	Teddy bear
🪆	Nesting dolls
🖼️	Framed picture
🪞	Mirror
🪟	Window
🛍️	Shopping bags
🛒	Shopping cart
🪄	Magic wand
🪅	Piñata
🏮	Red paper lantern
🪩	Mirror ball
✉️	Envelope
📩	Envelope with arrow
📨	Incoming envelope
📧	E-mail
💌	Love letter
📥	Inbox tray
📤	Outbox tray
📦	Package
🏷️	Label
🪧	Placard
📪	Closed mailbox with lowered flag
📫	Closed mailbox with raised flag
📬	Open mailbox with raised flag
📭	Open mailbox with lowered flag
📮	Postbox
📯	Postal horn
📜	Scroll
📃	Page with curl
📄	Page facing up
📑	Bookmark tabs
🧾	Receipt
📊	Bar chart
📈	Chart increasing
📉	Chart decreasing
🗒️	Spiral notepad
🗓️	Spiral calendar
📆	Tear-off calendar
📅	Calendar
🗑️	Wastebasket
📇	Card index
🗃️	Card file box
🗳️	Ballot box with ballot
🗄️	File cabinet
📋	Clipboard
📁	File folder
📂	Open file folder
🗂️	Card index dividers
🗞️	Rolled-up newspaper
📰	Newspaper
📓	Notebook
📔	Notebook with decorative cover
📒	Ledger
📕	Closed book
📗	Green book
📘	Blue book
📙	Orange book
📚	Books
📖	Open book
🔖	Bookmark
🧷	Safety pin
🔗	Link
📎	Paperclip
🖇️	Linked paperclips
📐	Triangular ruler
📏	Straight ruler
🧮	Abacus
📌	Pushpin
📍	Round pushpin
✂️	Scissors
🖊️	Pen
🖋️	Fountain pen
✒️	Black nib
🖌️	Paintbrush
🖍️	Crayon
📝	Memo
✏️	Pencil
🔍	Magnifying glass tilted left
🔎	Magnifying glass tilted right
🔏	Locked with pen
🔐	Locked with key
🔒	Locked
🔓	Unlocked
🕛	Twelve o’clock
🕧	Twelve-thirty
🕐	One o’clock
🕜	One-thirty
🕑	Two o’clock
🕝	Two-thirty
🕒	Three o’clock
🕞	Three-thirty
🕓	Four o’clock
🕟	Four-thirty
🕔	Five o’clock
🕠	Five-thirty
🕕	Six o’clock
🕡	Six-thirty
🕖	Seven o’clock
🕢	Seven-thirty
🕗	Eight o’clock
🕣	Eight-thirty
🕘	Nine o’clock
🕤	Nine-thirty
🕙	Ten o’clock
🕥	Ten-thirty
🕚	Eleven o’clock
🕦	Eleven-thirty
🔇	Muted speaker
🔈	Speaker low volume
🔉	Speaker medium volume
🔊	Speaker high volume
📢	Loudspeaker
📣	Megaphone
🔔	Bell
🔕	Bell with slash
💼	Briefcase
🪝	Hook
🪏	Shovel
🩼	Crutch
🩻	X-ray
🪪	Identification card
"""#
        ),
        RawCategory(
            id: "symbols",
            title: "Symbols",
            tabIcon: "❤️",
            tsvRows: #"""
❤️	Red heart
🩷	Pink heart
🧡	Orange heart
💛	Yellow heart
💚	Green heart
💙	Blue heart
🩵	Light blue heart
💜	Purple heart
🤎	Brown heart
🖤	Black heart
🩶	Grey heart
🤍	White heart
💔	Broken heart
❤️‍🔥	Heart on fire
❤️‍🩹	Mending heart
❣️	Heart exclamation
💕	Two hearts
💞	Revolving hearts
💓	Beating heart
💗	Growing heart
💖	Sparkling heart
💘	Heart with arrow
💝	Heart with ribbon
💟	Heart decoration
☮️	Peace symbol
✝️	Latin cross
☪️	Star and crescent
🕉️	Om
☸️	Wheel of dharma
✡️	Star of David
🔯	Dotted six-pointed star
🕎	Menorah
☯️	Yin yang
☦️	Orthodox cross
🛐	Place of worship
⛎	Ophiuchus
♈	Aries
♉	Taurus
♊	Gemini
♋	Cancer
♌	Leo
♍	Virgo
♎	Libra
♏	Scorpio
♐	Sagittarius
♑	Capricorn
♒	Aquarius
♓	Pisces
🆔	ID button
⚛️	Atom symbol
🉑	Japanese “acceptable” button
☢️	Radioactive
☣️	Biohazard
📴	Mobile phone off
📳	Vibration mode
🈶	Japanese “not free of charge” button
🈚	Japanese “free of charge” button
🈸	Japanese “application” button
🈺	Japanese “open for business” button
🈷️	Japanese “monthly amount” button
✴️	Eight-pointed star
🆚	VS button
💮	White flower
🉐	Japanese “bargain” button
㊙️	Japanese “secret” button
㊗️	Japanese “congratulations” button
🈴	Japanese “passing grade” button
🈵	Japanese “no vacancy” button
🈹	Japanese “discount” button
🈲	Japanese “prohibited” button
🅰️	A button (blood type)
🅱️	B button (blood type)
🆎	AB button (blood type)
🆑	CL button
🅾️	O button (blood type)
🆘	SOS button
❌	Cross mark
⭕	Hollow red circle
🛑	Stop sign
⛔	No entry
📛	Name badge
🚫	Prohibited
♨️	Hot springs
🚷	No pedestrians
🚯	No littering
🚳	No bicycles
🚱	Non-potable water
🔞	No one under eighteen
📵	No mobile phones
🚭	No smoking
❗	Red exclamation mark
❕	White exclamation mark
❓	Red question mark
❔	White question mark
‼️	Double exclamation mark
⁉️	Exclamation question mark
🔅	Dim button
🔆	Bright button
〽️	Part alternation mark
⚠️	Warning
🚸	Children crossing
🔱	Trident emblem
⚜️	Fleur-de-lis
🔰	Japanese symbol for beginner
♻️	Recycling symbol
✅	Check mark button
🈯	Japanese “reserved” button
💹	Chart increasing with yen
❇️	Sparkle
✳️	Eight-spoked asterisk
❎	Cross mark button
🌐	Globe with meridians
💠	Diamond with a dot
Ⓜ️	Circled M
🌀	Cyclone
🏧	ATM sign
🚾	Water closet
♿	Wheelchair symbol
🅿️	P button
🛗	Elevator
🈳	Japanese “vacancy” button
🈂️	Japanese “service charge” button
🛂	Passport control
🛃	Customs
🛄	Baggage claim
🛅	Left luggage
🚹	Men’s room
🚺	Women’s room
🚼	Baby symbol
🚻	Restroom
🚮	Litter in bin sign
🎦	Cinema
📶	Antenna bars
🈁	Japanese “here” button
🔣	Input symbols
ℹ️	Information
🔤	Input latin letters
🔡	Input latin lowercase
🔠	Input latin uppercase
🆖	NG button
🆗	OK button
🆙	UP! button
🆒	COOL button
🆕	NEW button
🆓	FREE button
0️⃣	Keycap: 0
1️⃣	Keycap: 1
2️⃣	Keycap: 2
3️⃣	Keycap: 3
4️⃣	Keycap: 4
5️⃣	Keycap: 5
6️⃣	Keycap: 6
7️⃣	Keycap: 7
8️⃣	Keycap: 8
9️⃣	Keycap: 9
🔟	Keycap: 10
#️⃣	Keycap: #
*️⃣	Keycap: *
⏏️	Eject button
▶️	Play button
⏸️	Pause button
⏯️	Play or pause button
⏹️	Stop button
⏺️	Record button
⏭️	Next track button
⏮️	Last track button
⏩	Fast-forward button
⏪	Fast reverse button
⏫	Fast up button
⏬	Fast down button
◀️	Reverse button
🔼	Upwards button
🔽	Downwards button
➡️	Right arrow
⬅️	Left arrow
⬆️	Up arrow
⬇️	Down arrow
↗️	Up-right arrow
↘️	Down-right arrow
↙️	Down-left arrow
↖️	Up-left arrow
↕️	Up-down arrow
↔️	Left-right arrow
↪️	Left arrow curving right
↩️	Right arrow curving left
⤴️	Right arrow curving up
⤵️	Right arrow curving down
🔀	Shuffle tracks button
🔁	Repeat button
🔂	Repeat single button
🔄	Counterclockwise arrows button
🔃	Clockwise vertical arrows
🎵	Musical note
🎶	Musical notes
➕	Plus
➖	Minus
➗	Divide
✖️	Multiply
🟰	Heavy equals sign
♾️	Infinity
💲	Heavy dollar sign
💱	Currency exchange
™️	Trade mark
©️	Copyright
®️	Registered
〰️	Wavy dash
➰	Curly loop
➿	Double curly loop
🔚	END arrow
🔙	BACK arrow
🔛	ON! arrow
🔝	TOP arrow
🔜	SOON arrow
✔️	Check mark
☑️	Check box with check
🔘	Radio button
🔴	Red circle
🟠	Orange circle
🟡	Yellow circle
🔵	Blue circle
🟣	Purple circle
⚫	Black circle
⚪	White circle
🟤	Brown circle
🔺	Red triangle pointed up
🔻	Red triangle pointed down
🔸	Small orange diamond
🔹	Small blue diamond
🔶	Large orange diamond
🔷	Large blue diamond
🔳	White square button
🔲	Black square button
▪️	Black small square
▫️	White small square
◾	Black medium-small square
◽	White medium-small square
◼️	Black medium square
◻️	White medium square
🟥	Red square
🟧	Orange square
🟨	Yellow square
🟩	Green square
🟦	Blue square
🟪	Purple square
⬛	Black large square
⬜	White large square
🟫	Brown square
🪯	Khanda
🛜	Wireless
♀️	Female sign
♂️	Male sign
⚕️	Medical symbol
🫟	Splatter
🔢	Input numbers
🟢	Green circle
"""#
        ),
        RawCategory(
            id: "flags",
            title: "Flags",
            tabIcon: "🏁",
            tsvRows: #"""
🏳️	White flag
🏴	Black flag
🏁	Chequered flag
🚩	Triangular flag
🏴‍☠️	Pirate flag
🇺🇳	Flag: United Nations
🎌	Crossed flags
🏴󠁧󠁢󠁥󠁮󠁧󠁿	Flag: England
🏴󠁧󠁢󠁳󠁣󠁴󠁿	Flag: Scotland
🏴󠁧󠁢󠁷󠁬󠁳󠁿	Flag: Wales
🇦🇫	Flag: Afghanistan
🇦🇱	Flag: Albania
🇩🇿	Flag: Algeria
🇦🇸	Flag: American Samoa
🇦🇩	Flag: Andorra
🇦🇴	Flag: Angola
🇦🇮	Flag: Anguilla
🇦🇶	Flag: Antarctica
🇦🇬	Flag: Antigua & Barbuda
🇦🇷	Flag: Argentina
🇦🇲	Flag: Armenia
🇦🇼	Flag: Aruba
🇦🇨	Flag: Ascension Island
🇦🇺	Flag: Australia
🇦🇹	Flag: Austria
🇦🇿	Flag: Azerbaijan
🇧🇸	Flag: Bahamas
🇧🇭	Flag: Bahrain
🇧🇩	Flag: Bangladesh
🇧🇧	Flag: Barbados
🇧🇾	Flag: Belarus
🇧🇪	Flag: Belgium
🇧🇿	Flag: Belize
🇧🇯	Flag: Benin
🇧🇲	Flag: Bermuda
🇧🇹	Flag: Bhutan
🇧🇴	Flag: Bolivia
🇧🇦	Flag: Bosnia & Herzegovina
🇧🇼	Flag: Botswana
🇧🇻	Flag: Bouvet Island
🇧🇷	Flag: Brazil
🇮🇴	Flag: British Indian Ocean Territory
🇻🇬	Flag: British Virgin Islands
🇧🇳	Flag: Brunei
🇧🇬	Flag: Bulgaria
🇧🇫	Flag: Burkina Faso
🇧🇮	Flag: Burundi
🇰🇭	Flag: Cambodia
🇨🇲	Flag: Cameroon
🇨🇦	Flag: Canada
🇮🇨	Flag: Canary Islands
🇨🇻	Flag: Cape Verde
🇧🇶	Flag: Caribbean Netherlands
🇰🇾	Flag: Cayman Islands
🇨🇫	Flag: Central African Republic
🇪🇦	Flag: Ceuta & Melilla
🇹🇩	Flag: Chad
🇨🇱	Flag: Chile
🇨🇳	Flag: China
🇨🇽	Flag: Christmas Island
🇨🇵	Flag: Clipperton Island
🇨🇨	Flag: Cocos (Keeling) Islands
🇨🇴	Flag: Colombia
🇰🇲	Flag: Comoros
🇨🇬	Flag: Congo - Brazzaville
🇨🇩	Flag: Congo - Kinshasa
🇨🇰	Flag: Cook Islands
🇨🇷	Flag: Costa Rica
🇭🇷	Flag: Croatia
🇨🇺	Flag: Cuba
🇨🇼	Flag: Curaçao
🇨🇾	Flag: Cyprus
🇨🇿	Flag: Czechia
🇨🇮	Flag: Côte d’Ivoire
🇩🇰	Flag: Denmark
🇩🇬	Flag: Diego Garcia
🇩🇯	Flag: Djibouti
🇩🇲	Flag: Dominica
🇩🇴	Flag: Dominican Republic
🇪🇨	Flag: Ecuador
🇪🇬	Flag: Egypt
🇸🇻	Flag: El Salvador
🇬🇶	Flag: Equatorial Guinea
🇪🇷	Flag: Eritrea
🇪🇪	Flag: Estonia
🇸🇿	Flag: Eswatini
🇪🇹	Flag: Ethiopia
🇪🇺	Flag: European Union
🇫🇰	Flag: Falkland Islands
🇫🇴	Flag: Faroe Islands
🇫🇯	Flag: Fiji
🇫🇮	Flag: Finland
🇫🇷	Flag: France
🇬🇫	Flag: French Guiana
🇵🇫	Flag: French Polynesia
🇹🇫	Flag: French Southern Territories
🇬🇦	Flag: Gabon
🇬🇲	Flag: Gambia
🇬🇪	Flag: Georgia
🇩🇪	Flag: Germany
🇬🇭	Flag: Ghana
🇬🇮	Flag: Gibraltar
🇬🇷	Flag: Greece
🇬🇱	Flag: Greenland
🇬🇩	Flag: Grenada
🇬🇵	Flag: Guadeloupe
🇬🇺	Flag: Guam
🇬🇹	Flag: Guatemala
🇬🇬	Flag: Guernsey
🇬🇳	Flag: Guinea
🇬🇼	Flag: Guinea-Bissau
🇬🇾	Flag: Guyana
🇭🇹	Flag: Haiti
🇭🇲	Flag: Heard & McDonald Islands
🇭🇳	Flag: Honduras
🇭🇰	Flag: Hong Kong SAR China
🇭🇺	Flag: Hungary
🇮🇸	Flag: Iceland
🇮🇳	Flag: India
🇮🇩	Flag: Indonesia
🇮🇷	Flag: Iran
🇮🇶	Flag: Iraq
🇮🇪	Flag: Ireland
🇮🇲	Flag: Isle of Man
🇮🇱	Flag: Israel
🇮🇹	Flag: Italy
🇯🇲	Flag: Jamaica
🇯🇵	Flag: Japan
🇯🇪	Flag: Jersey
🇯🇴	Flag: Jordan
🇰🇿	Flag: Kazakhstan
🇰🇪	Flag: Kenya
🇰🇮	Flag: Kiribati
🇽🇰	Flag: Kosovo
🇰🇼	Flag: Kuwait
🇰🇬	Flag: Kyrgyzstan
🇱🇦	Flag: Laos
🇱🇻	Flag: Latvia
🇱🇧	Flag: Lebanon
🇱🇸	Flag: Lesotho
🇱🇷	Flag: Liberia
🇱🇾	Flag: Libya
🇱🇮	Flag: Liechtenstein
🇱🇹	Flag: Lithuania
🇱🇺	Flag: Luxembourg
🇲🇴	Flag: Macao SAR China
🇲🇬	Flag: Madagascar
🇲🇼	Flag: Malawi
🇲🇾	Flag: Malaysia
🇲🇻	Flag: Maldives
🇲🇱	Flag: Mali
🇲🇹	Flag: Malta
🇲🇭	Flag: Marshall Islands
🇲🇶	Flag: Martinique
🇲🇷	Flag: Mauritania
🇲🇺	Flag: Mauritius
🇾🇹	Flag: Mayotte
🇲🇽	Flag: Mexico
🇫🇲	Flag: Micronesia
🇲🇩	Flag: Moldova
🇲🇨	Flag: Monaco
🇲🇳	Flag: Mongolia
🇲🇪	Flag: Montenegro
🇲🇸	Flag: Montserrat
🇲🇦	Flag: Morocco
🇲🇿	Flag: Mozambique
🇲🇲	Flag: Myanmar (Burma)
🇳🇦	Flag: Namibia
🇳🇷	Flag: Nauru
🇳🇵	Flag: Nepal
🇳🇱	Flag: Netherlands
🇳🇨	Flag: New Caledonia
🇳🇿	Flag: New Zealand
🇳🇮	Flag: Nicaragua
🇳🇪	Flag: Niger
🇳🇬	Flag: Nigeria
🇳🇺	Flag: Niue
🇳🇫	Flag: Norfolk Island
🇰🇵	Flag: North Korea
🇲🇰	Flag: North Macedonia
🇲🇵	Flag: Northern Mariana Islands
🇳🇴	Flag: Norway
🇴🇲	Flag: Oman
🇵🇰	Flag: Pakistan
🇵🇼	Flag: Palau
🇵🇸	Flag: Palestinian Territories
🇵🇦	Flag: Panama
🇵🇬	Flag: Papua New Guinea
🇵🇾	Flag: Paraguay
🇵🇪	Flag: Peru
🇵🇭	Flag: Philippines
🇵🇳	Flag: Pitcairn Islands
🇵🇱	Flag: Poland
🇵🇹	Flag: Portugal
🇵🇷	Flag: Puerto Rico
🇶🇦	Flag: Qatar
🇷🇴	Flag: Romania
🇷🇺	Flag: Russia
🇷🇼	Flag: Rwanda
🇷🇪	Flag: Réunion
🇼🇸	Flag: Samoa
🇸🇲	Flag: San Marino
🇨🇶	Flag: Sark
🇸🇦	Flag: Saudi Arabia
🇸🇳	Flag: Senegal
🇷🇸	Flag: Serbia
🇸🇨	Flag: Seychelles
🇸🇱	Flag: Sierra Leone
🇸🇬	Flag: Singapore
🇸🇽	Flag: Sint Maarten
🇸🇰	Flag: Slovakia
🇸🇮	Flag: Slovenia
🇸🇧	Flag: Solomon Islands
🇸🇴	Flag: Somalia
🇿🇦	Flag: South Africa
🇬🇸	Flag: South Georgia & South Sandwich Islands
🇰🇷	Flag: South Korea
🇸🇸	Flag: South Sudan
🇪🇸	Flag: Spain
🇱🇰	Flag: Sri Lanka
🇧🇱	Flag: St. Barthélemy
🇸🇭	Flag: St. Helena
🇰🇳	Flag: St. Kitts & Nevis
🇱🇨	Flag: St. Lucia
🇲🇫	Flag: St. Martin
🇵🇲	Flag: St. Pierre & Miquelon
🇻🇨	Flag: St. Vincent & Grenadines
🇸🇩	Flag: Sudan
🇸🇷	Flag: Suriname
🇸🇯	Flag: Svalbard & Jan Mayen
🇸🇪	Flag: Sweden
🇨🇭	Flag: Switzerland
🇸🇾	Flag: Syria
🇸🇹	Flag: São Tomé & Príncipe
🇹🇼	Flag: Taiwan
🇹🇯	Flag: Tajikistan
🇹🇿	Flag: Tanzania
🇹🇭	Flag: Thailand
🇹🇱	Flag: Timor-Leste
🇹🇬	Flag: Togo
🇹🇰	Flag: Tokelau
🇹🇴	Flag: Tonga
🇹🇹	Flag: Trinidad & Tobago
🇹🇦	Flag: Tristan da Cunha
🇹🇳	Flag: Tunisia
🇹🇲	Flag: Turkmenistan
🇹🇨	Flag: Turks & Caicos Islands
🇹🇻	Flag: Tuvalu
🇹🇷	Flag: Türkiye
🇺🇲	Flag: U.S. Outlying Islands
🇻🇮	Flag: U.S. Virgin Islands
🇺🇬	Flag: Uganda
🇺🇦	Flag: Ukraine
🇦🇪	Flag: United Arab Emirates
🇬🇧	Flag: United Kingdom
🇺🇸	Flag: United States
🇺🇾	Flag: Uruguay
🇺🇿	Flag: Uzbekistan
🇻🇺	Flag: Vanuatu
🇻🇦	Flag: Vatican City
🇻🇪	Flag: Venezuela
🇻🇳	Flag: Vietnam
🇼🇫	Flag: Wallis & Futuna
🇪🇭	Flag: Western Sahara
🇾🇪	Flag: Yemen
🇿🇲	Flag: Zambia
🇿🇼	Flag: Zimbabwe
🇦🇽	Flag: Åland Islands
"""#
        ),
    ]
}
