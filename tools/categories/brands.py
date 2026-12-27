"""Takes the names of shops out of name-suggestion-index (OpenStreetMap, BSD 3-Clause)
and writes brands.tsv. Usage: python3 brands.py path/to/nsi.json"""
import json, sys

KINDS = {
    'cat_groceries': 'shop/supermarket shop/convenience shop/butcher shop/seafood shop/greengrocer shop/dairy shop/cheese '
        'shop/alcohol shop/wine shop/beverages shop/confectionery shop/chocolate shop/frozen_food shop/farm shop/health_food '
        'shop/deli shop/water shop/tea shop/coffee shop/general shop/food shop/nuts shop/spices shop/pasta shop/wholesale amenity/marketplace',
    'cat_restaurants': 'amenity/cafe amenity/fast_food amenity/restaurant amenity/bar amenity/pub amenity/ice_cream '
        'amenity/food_court shop/bakery shop/pastry amenity/biergarten',
    'cat_transport': 'amenity/fuel amenity/taxi amenity/parking amenity/car_wash amenity/car_rental amenity/bicycle_rental '
        'amenity/charging_station shop/car_repair shop/car_parts shop/tyres amenity/scooter_rental amenity/car_sharing '
        'amenity/driving_school shop/car amenity/vehicle_inspection highway/bus_stop',
    'cat_housing': 'office/telecommunication shop/doityourself shop/hardware shop/furniture shop/houseware shop/bed '
        'shop/kitchen shop/curtain shop/paint shop/tiles shop/flooring shop/laundry shop/dry_cleaning shop/lighting '
        'shop/interior_decoration shop/garden_centre shop/household_linen shop/trade shop/carpet office/energy_supplier '
        'office/estate_agent shop/bathroom_furnishing shop/electrical shop/window_blind shop/doors amenity/storage_rental',
    'cat_health': 'amenity/pharmacy amenity/clinic amenity/doctors amenity/dentist amenity/hospital amenity/veterinary '
        'shop/optician shop/medical_supply shop/hearing_aids shop/nutrition_supplements healthcare/laboratory '
        'healthcare/blood_donation healthcare/physiotherapist healthcare/clinic shop/chemist',
    'cat_shopping': 'shop/clothes shop/shoes shop/jewelry shop/electronics shop/computer shop/mobile_phone shop/cosmetics '
        'shop/perfumery shop/toys shop/books shop/stationery shop/gift shop/florist shop/sports shop/outdoor shop/bag '
        'shop/department_store shop/variety_store shop/fashion_accessories shop/fabric shop/watches shop/baby_goods shop/pet '
        'shop/beauty shop/hairdresser shop/second_hand shop/mall shop/bicycle shop/appliance shop/photo shop/video_games '
        'shop/musical_instrument shop/craft shop/leather shop/underwear',
    'cat_entertainment': 'amenity/cinema amenity/nightclub leisure/fitness_centre leisure/bowling_alley leisure/amusement_arcade '
        'leisure/escape_game leisure/trampoline_park leisure/dance leisure/sports_centre leisure/water_park tourism/hotel '
        'tourism/hostel tourism/motel tourism/museum shop/travel_agency amenity/casino shop/bookmaker shop/lottery '
        'leisure/indoor_play tourism/theme_park shop/ticket leisure/adult_gaming_centre',
    'none': 'amenity/bank amenity/school amenity/kindergarten amenity/college amenity/university amenity/post_office '
        'amenity/money_transfer amenity/bureau_de_change office/insurance amenity/courier amenity/prep_school '
        'amenity/language_school amenity/payment_terminal shop/copyshop office/financial office/government',
}
NEAR = {'kg', 'kz', 'ru', 'uz', 'tj', 'by', 'ua', 'tr', '001'}

data = json.load(open(sys.argv[1]))['nsi']
rows = set()
for category, kinds in KINDS.items():
    for path, group in data.items():
        tree, _, kind = path.partition('/')
        if tree not in ('brands', 'operators') or kind not in kinds.split():
            continue
        for item in group['items']:
            # Brands of far countries add nothing to the result.
            if not NEAR & {str(x).lower() for x in item['locationSet'].get('include', [])}:
                continue
            tags = item['tags']
            names = {v for k, v in tags.items() if k in ('name', 'brand', 'operator', 'short_name') or
                     k in ('name:ru', 'brand:ru', 'name:en', 'brand:en', 'name:ky', 'name:kk', 'name:tr')}
            names |= set(item.get('matchNames', []))
            for n in names:
                letters = [c for c in n if c.isalpha()]
                if letters and all(c.lower() in 'abcdefghijklmnopqrstuvwxyzабвгдеёжзийклмнопрстуфхцчшщъыьэюяңөүқғәіұһäöüçğışéèáíóúñ' for c in letters):
                    rows.add((category, ' '.join(n.split())))
with open('brands.tsv', 'w') as f:
    f.write('# name-suggestion-index contributors, BSD 3-Clause, https://github.com/osmlab/name-suggestion-index\n')
    for r in sorted(rows):
        f.write('\t'.join(r) + '\n')
print(len(rows))
